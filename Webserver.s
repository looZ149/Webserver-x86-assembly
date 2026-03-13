.intel_syntax noprefix
.global _start
.section .rodata
resp:
  .ascii "HTTP/1.0 200 OK\r\n\r\n"
resp_end:

.section .text
_start:
# Create Socket
mov rax, 0x29
mov rdi, 0x2
mov rsi, 0x1
mov rdx, 0x0
syscall

# Connect Socket to IP with bind
mov rdi, rax #rax holds return value of syscall, so the new FD
mov r8, rdi # keep the FD save in a reg
mov rbp, rsp
sub rsp, 0x500
xor rax, rax
mov qword [rsp+0], rax # Zero out the space we just made in the stack
mov qword [rsp+8], rax
mov word ptr [rsp+0], 0x2
mov word ptr [rsp+2], 0x5000
mov dword ptr [rsp+4], 0
mov rax, 60

lea rsi, [rsp]
mov rdx, 16 # size of sockaddr_struct
mov rax, 0x31 # number for bind syscall
syscall

# Now we have to set up the Socket for listening
mov rdi, r8 
mov rsi, 3
mov rax, 0x32
syscall


accept_loop:
# Gotta accept incoming connections now

mov rdi, r8 # FD once again as arg1
mov rsi, 0 # struct sockaddr ptr but nullable
mov rdx, 0 # socketlen, nullable
mov rax, 0x2b # num for syscall
syscall
mov r9, rax # need new FD where accepted connection awaits


# We have to fork now and close the newly created handle immediately?
mov rax, 0x39
syscall
# Save the return value of fork for cmp later on
mov r13, rax

#check if we are child or parent and continue based on that 
cmp r13, 0
jne parentStuff
jmp childStuff

parentStuff:
mov rdi, r9
mov rax, 3
syscall
jmp accept_loop

childStuff:
# once again we have to close the old FD
mov rdi, r8
mov rax, 3
syscall

# We have to read the request first
mov rdi, r9
lea rsi, [rsp+8] 
mov rdx, 500 # n bytes we want to read
mov rax, 0
syscall
mov r15, rax # safe the total read size to extract body later on

# Probably enough to just check first byte? its either G or P

movzx rsi, byte ptr [rsp+8]
cmp rsi, 0x47 #G
jne checkRequestP
jmp getRequest

checkRequestP:
movzx rsi, byte ptr [rsp+8]
cmp rsi, 0x50 #P
jne Exit
jmp postRequest

getRequest:
mov rsi, 0
loopGet:
add rsi, 1
cmp byte ptr [rsp+12+rsi], 0x20
jne loopGet
mov byte ptr [rsp+12+rsi], 0x0

# Open the file
lea rdi, [rsp+12]
mov rsi, 0
mov rax, 2
syscall
mov r10, rax # safe the FD, we have to read it


# Read the opened File
mov rdi, r10
lea rsi, [rsp+8]
mov rdx, 500
mov rax, 0
syscall
mov r15, rax # Safe total bytes we've read

# Write static response first
mov rdi, r9
lea rsi, [rip+resp]
mov rdx, resp_end - resp
mov rax, 1
syscall

# Gotta Write back to R9 as FD i guess?
mov rdi, r9
lea rsi, [rsp+8]
mov rdx, r15
mov rax, 1
syscall

# Close the FD's ??
mov rax, 3
mov rdi, r9
syscall
mov rax, 3
mov rdi, r10
syscall
jmp Exit


postRequest:
# we need to loop trough the buffer and check for ' ' and safe the size
mov rsi, 0
loop:
add rsi, 1
cmp byte ptr [rsp+12+rsi], 0x20
jne loop
mov byte ptr [rsp+12+rsi], 0x0

# Now Open whatever the fuck we get asked to 
lea rdi, [rsp+13] # buffer from reading
mov rsi, 65
mov rax, 2
mov rdx, 0777 #mode for open
syscall
# Returns a new FD, we prolly need to close the connection on that one? 
mov r10, rax # keep the new FD for the opened file for now

# have to read the new FD
# mov rdi, r10
# lea rsi, [rsp+16] # we skip 8 bytes, need to somehow do that dynamically like.. idk how yet

#mov rdx, 256
#mov rax, 0
#syscall
# returns size we have actually read

# close the FD immediately
#mov rdi, r10
#mov rax, 3
#syscall

#prepare a counter for the loop
mov rcx, 0

# Get the actual body of the connection
extractBody:
add rcx, 1
sub r15, 1
cmp rcx, 256
je Exit
movzx rdi, byte ptr [rsp+8+r15]
cmp rdi, 0x0A # Check if its \n
jne extractBody
# need total length of string here
# probably something like total read length - r15?
mov r14, rcx # len of content string
add r15, 1
sub r14, 1
# need to add and sub one cuz of the loop 
# Write Body to File
mov rdi, r10
lea rsi, [rsp+8+r15]
mov rdx, r14
mov rax, 1
syscall

# Close FD3
mov rdi, r10
mov rax, 3
syscall

# Write HTTP static response to FD4
mov rdi, r9
lea rsi, [rip+resp]
mov rdx, resp_end - resp
mov rax, 1
syscall

# close FD4
#mov rdi, r9
#mov rax, 3
#syscall

# Write Dynamic Response
#mov rdi, r9 # FD
#lea rsi, [rsp+24] 
#pop rdx
#mov rax, 1
#syscall



Exit:

# Exit
mov rax, 0x3C
mov rdi, 0x0
syscall
