.globl dot
.type dot,@function

dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax

    mov %rdi, %r8
    and $-4, %r8        # r8 = n rounded down to multiple of 4

    cmp %r8, %rax
    jge .Lreduce

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    cmp %r8, %rax
    jl .Lvec_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    cmp %rdi, %rax
    jge .Ldone

.Ltail_loop:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $1, %rax
    cmp %rdi, %rax
    jl .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size dot,.-dot
