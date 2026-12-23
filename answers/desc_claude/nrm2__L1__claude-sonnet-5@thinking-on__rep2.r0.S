.globl nrm2
.type nrm2,@function
nrm2:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .Ltail
.Lvec:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    dec %rcx
    jnz .Lvec
.Ltail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lscalar:
    cmp %rdi, %rax
    jge .Ldone
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .Lscalar
.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
