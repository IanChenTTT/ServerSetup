# Ubuntu Server 24 LTS Setup

This is the shell script for setup server 

1. user 
2. SSH
3. firewall
4. docker // include rootless

## How to run it

```bash
git clone https://github.com/IanChenTTT/ServerSetup.git
cd ServerSetup
chmod 700 setup.sh 
./setup.sh && exit
```
To test with docker with minimal app use docker official awsome compose

```bash
git clone --depth 1 --filter=blob:none --sparse https://github.com/docker/awesome-compose.git
cd awesome-compose
git sparse-checkout set nginx-golang
cd nginx-golang
```

