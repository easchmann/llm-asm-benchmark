# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10           # r
    movq    %rdi, %r11
    andq    $-4, %r11               # m rounded down to multiple of 4

    # ---- s[j] = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz4:
    cmpq    %r11, %rax
    jae     .Lz1
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lz4
.Lz1:
    cmpq    %rdi, %rax
    jae     .Lmain
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lz1

    # ---- main loop over rows i ----
.Lmain:
.Li:
    vbroadcastsd (%r10), %ymm0      # r[i]
    vxorpd  %ymm1, %ymm1, %ymm1     # q accumulator
    xorl    %eax, %eax
.Lj4:
    cmpq    %r11, %rax
    jae     .Ljred
    vmovupd (%rdx,%rax,8), %ymm2            # A[i*m+j .. +3]
    vmulpd  %ymm0, %ymm2, %ymm3             # r[i]*A
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3     # s + r[i]*A
    vmovupd %ymm3, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm2, %ymm2      # A*p
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Lj4

.Ljred:
    # horizontal reduction of ymm1 into xmm1[0]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Ljt:
    cmpq    %rdi, %rax
    jae     .Lstore
    vmovsd  (%rdx,%rax,8), %xmm2            # A[i*m+j]
    vmulsd  %xmm0, %xmm2, %xmm3             # r[i]*A
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm2, %xmm2      # A*p
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ljt

.Lstore:
    vmovsd  %xmm1, (%r8)                    # q[i]
    addq    $8, %r8
    addq    $8, %r10
    leaq    (%rdx,%rdi,8), %rdx             # next row of A
    decq    %rsi
    jnz     .Li

    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
