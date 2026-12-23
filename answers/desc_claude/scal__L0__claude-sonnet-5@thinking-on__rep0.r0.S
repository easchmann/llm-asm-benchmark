.text
.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

scal:
    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}, xmm0 low 64 bits still = a
    xor %rcx, %rcx                 # rcx = current index

    mov %rdi, %rax
    cmp $4, %rax
    jl .Ltail

.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    add $4, %rcx

    mov %rdi, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jge .Lloop4

.Ltail:
    cmp %rcx, %rdi
    je .Ldone

.Ltailloop:
    vmulsd (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    inc %rcx
    cmp %rcx, %rdi
    jne .Ltailloop

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
