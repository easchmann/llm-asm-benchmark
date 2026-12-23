    .text
    .globl  bicg
    .type   bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10           # r
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %rbx
    andq    $-8, %rbx               # m rounded down to multiple of 8
    movq    %rdi, %r12
    andq    $-4, %r12               # m rounded down to multiple of 4

    # ---- s[j] = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz4:
    cmpq    %r12, %rax
    jge     .Lz1
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lz4
.Lz1:
    cmpq    %rdi, %rax
    jge     .Lzdone
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lz1
.Lzdone:

    xorl    %r11d, %r11d            # i = 0
.Louter:
    vbroadcastsd (%r10,%r11,8), %ymm0   # r[i]
    vxorpd  %ymm1, %ymm1, %ymm1         # q accumulators
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %xmm3, %xmm3, %xmm3         # scalar q accumulator
    xorl    %eax, %eax                  # j = 0

.Lj8:
    cmpq    %rbx, %rax
    jge     .Lj4
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd 32(%rdx,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm0, %ymm6
    vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)
    vmulpd  %ymm5, %ymm0, %ymm7
    vaddpd  32(%rcx,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, 32(%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmulpd  32(%r9,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $8, %rax
    jmp     .Lj8

.Lj4:
    cmpq    %r12, %rax
    jge     .Lj1
    vmovupd (%rdx,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm0, %ymm6
    vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $4, %rax

.Lj1:
    cmpq    %rdi, %rax
    jge     .Lred
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm0, %xmm6
    vaddsd  (%rcx,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rax
    jmp     .Lj1

.Lred:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r11,8)

    leaq    (%rdx,%rdi,8), %rdx     # next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Louter

    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
