.globl dot
.text
.p2align 4
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
    mov %rdi, %rcx
    and $-4, %rcx          # rcx = n rounded down to multiple of 4
    test %rcx, %rcx
    je .Ltail

.Lloop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add $4, %rax
    cmp %rcx, %rax
    jl .Lloop

.Ltail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    cmp %rdi, %rax
    jge .Ldone
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdx,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
