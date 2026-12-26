.text
.globl dot
.type dot,@function
dot:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax

    cmp $4, %rdi
    jl .Ltail

    mov %rdi, %r8
    and $-4, %r8

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $4, %rax
    cmp %r8, %rax
    jl .Lloop4

.Ltail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar:
    cmp %rdi, %rax
    jge .Ldone
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdx,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .Lscalar

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
