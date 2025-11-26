# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

import os
import json
from urllib import request
import ipaddress

# AWS services to return for default API
default_services = os.getenv('SERVICES', 'CLOUDFRONT_ORIGIN_FACING').split(',')
if default_services == ['']: 
  default_services = ['CLOUDFRONT_ORIGIN_FACING']         

# Search function: check if valid IP address
def is_ipAddress(address):
  try:
    ipaddress.ip_address(address)
    return True
  except ValueError:
    return False
def is_ipv4(address):
  try:
    ipaddress.IPv4Address(address)
    return True
  except ValueError:
    return False

def lambda_handler(event, context):  

  # load ip-ranges.json
  response = request.urlopen('https://ip-ranges.amazonaws.com/ip-ranges.json')
  data = response.read()
  ipranges_json = json.loads(data)
  createDate = ipranges_json['createDate']
  syncToken = ipranges_json['syncToken']

  url = event['requestContext']['http']['path']
  if url.lower() == '/favicon.ico':
    return {
      'statusCode': 404,
      'body': 'Not Found!',
      "headers": {
          "content-type": "text/html"
        }
      }
  elif url.lower() == '/robots.txt':
    return {
      'statusCode': 200,
      'body' : 'User-agent: *\nDisallow: /',
      "headers": {
         "content-type": "text/plain"
      }
    }
  elif url.lower() == '/createdate':
    return {
      'statusCode': 200,
      'body' : createDate,
      "headers": {
         "content-type": "text/plain"
      }
    }
  elif url.lower() == '/synctoken':
    return {
      'statusCode': 200,
      'body' : syncToken,
      "headers": {
         "content-type": "text/plain"
      }
    }

  # available aws services/regions/network_border_groups
  all_aws_services = list()
  all_aws_regions = list()
  all_aws_networks = list()

  for i in ipranges_json['prefixes']:
    if i['service'] not in all_aws_services:
      all_aws_services.append(i['service'])
    if i['region'] not in all_aws_regions:
      all_aws_regions.append(i['region'])
    if i['network_border_group'] not in all_aws_networks:
      all_aws_networks.append(i['network_border_group'])

  args = url.split('/')
  responseBody = ''

  # SERVICES and REGIONS to filter by?
  SERVICES = all_aws_services.copy()
  REGIONS = all_aws_regions.copy()
  NETWORKS = all_aws_networks.copy()
  # return list of all prefixes / services / regions / network_border_groups
  if len(args) == 2:
    SERVICES = default_services
    if args[1].upper() == 'SERVICE':
      responseBody = all_aws_services
    elif args[1].upper() == 'REGION':
      responseBody = all_aws_regions
    elif args[1].upper() == 'NETWORK':
      responseBody = all_aws_networks
    elif args[1].upper() == "SEARCH":
      responseBody = list()
      responseBody.append("Enter a IP address to query")
    if responseBody != '':
      return {
        'statusCode': 200,
        'body': '\n'.join(sorted(responseBody)),
        "headers": {
          "content-type": "text/plain",
          "path" : url,
          "syncToken": ipranges_json['syncToken'],
          "createDate": ipranges_json['createDate']
          }
      }
  elif len(args) >= 3:
    # /SERVICE/<SERVICE>/<REGION>
    if args[1].upper()=='SERVICE' and args[2] in all_aws_services:
      SERVICES = [args[2]]
      if len(args) >=4 and args[3] in all_aws_regions:
        REGIONS = [args[3]]
    # /REGION/<REGION>/<SERVICE>
    elif args[1].upper()=='REGION' and args[2] in all_aws_regions:
      REGIONS = [args[2]]
      if len(args) >=4 and args[3] in all_aws_services:
        SERVICES= [args[3]]
    # /NETWORK/<NETWORK>/<SERVICE>
    elif args[1].upper()=='NETWORK' and args[2] in all_aws_networks:
      NETWORKS = [args[2]]
      if len(args) >=4 and args[3] in all_aws_services:
        SERVICES= [args[3]]
    # /SEARCH/<IPv4 or IPv6 Address>
    elif args[1].upper() == 'SEARCH' and is_ipAddress(args[2]):
      aws_ranges = list()
      ip_object = ipaddress.ip_address(args[2])
      if is_ipv4(args[2]):
        for i in ipranges_json['prefixes']:
          if ip_object in ipaddress.ip_network(i['ip_prefix']):
            aws_ranges.append(i['ip_prefix'] + "," + i['region'] + "," + i["service"] + "," + i["network_border_group"])
      else:
        for i in ipranges_json['ipv6_prefixes']:
          if ip_object in ipaddress.ip_network(i['ipv6_prefix']):
            aws_ranges.append(i['ipv6_prefix'] + "," + i['region'] + "," + i["service"] + "," + i["network_border_group"])
      if len(aws_ranges) > 0:
        aws_ranges.insert(0, 'ip_prefix,region,service,network_border_group')
        return {
          'statusCode': 200,
          'body': '\n'.join(aws_ranges),
          "headers": {
            "content-type": "text/plain",
            "path" : url,
            "syncToken": ipranges_json['syncToken'],
            "createDate": ipranges_json['createDate']
          }
        }
      else:
        return {
          'statusCode': 404,
          'body': 'Not AWS IP address',
          "headers": {
            "content-type": "text/html"
          }
        }
    else:
      return {
        'statusCode': 404,
        'body': 'Not Found!',
        "headers": {
          "content-type": "text/html"
        }
      }

  # IPv4 / IPv6 only? :
  ipv4_only = url.upper().endswith('/IPV4.TXT')
  ipv6_only = url.upper().endswith('/IPV6.TXT')              

  prefixes = ''
  aws_region = list()
  aws_service = list()
  aws_network = list()

  ipv4_prefixes = list()
  if not ipv6_only:
    for i in ipranges_json['prefixes']:
      if i['service'] in SERVICES and i['region'] in REGIONS and i['network_border_group'] in NETWORKS and i['ip_prefix'] not in ipv4_prefixes:
        ipv4_prefixes.append(i['ip_prefix'])
        if i['region'] not in aws_region:
          aws_region.append(i['region'])
        if i['service'] not in aws_service:
          aws_service.append(i['service'])
        if i['network_border_group'] not in aws_network:
          aws_network.append(i['network_border_group'])
    prefixes = '\n'.join(sorted(ipv4_prefixes, key = ipaddress.IPv4Network))

  ipv6_prefixes = list()
  if not ipv4_only:
    for i in ipranges_json['ipv6_prefixes']:
      if i['service'] in SERVICES and i['region'] in REGIONS and i['network_border_group'] in NETWORKS and i['ipv6_prefix'] not in ipv6_prefixes:
        ipv6_prefixes.append(i['ipv6_prefix'])
        if i['region'] not in aws_region:
          aws_region.append(i['region'])
        if i['service'] not in aws_service:
          aws_service.append(i['service'])
        if i['network_border_group'] not in aws_network:
          aws_network.append(i['network_border_group'])
    if len(prefixes) > 0:
      prefixes += '\n'
    prefixes += '\n'.join(sorted(ipv6_prefixes, key = ipaddress.IPv6Network))

  sourceIp = event['requestContext']['http']['sourceIp']

  print(f'Source IP:{sourceIp}, Path:{url}, IPv4 Prefixes:{len(ipv4_prefixes)}, IPv6 Prefixes:{len(ipv6_prefixes)}, createDate:{createDate}, syncToken:{syncToken}')
  return {
    'statusCode': 200,
    'body': prefixes,
    "headers": {
      "content-type": "text/plain",
      "aws-service" : ','.join(sorted(aws_service)),
      "aws-region" : ','.join(sorted(aws_region)),
      "aws-network" : ','.join(sorted(aws_network)),
      "path" : url,
      "syncToken": syncToken,
      "createDate": createDate
      }
    }