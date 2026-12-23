    .text
    .globl bicg
    .type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10           # r pointer

    # ---- s[0..m-1] = 0 ----
    xorq    %r11, %r11
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdi, %rax
    andq    $-4, %rax
.Lz4:
    cmpq    %rax, %r11
    jae     .Lz1
    vmovupd %ymm0, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     .Lz4
.Lz1:
    cmpq    %rdi, %r11
    jae     .Lrow
    vmovsd  %xmm0, (%rcx,%r11,8)
    incq    %r11
    jmp     .Lz1

    # ---- loop over rows ----
.Lrow:
    vbroadcastsd (%r10), %ymm1      # r[i]
    vxorpd  %ymm2, %ymm2, %ymm2     # acc0
    vxorpd  %ymm3, %ymm3, %ymm3     # acc1
    xorq    %r11, %r11
    movq    %rdi, %rax
    andq    $-8, %rax
.L8:
    cmpq    %rax, %r11
    jae     .L4
    vmovupd (%rdx,%r11,8), %ymm4
    vmovupd 32(%rdx,%r11,8), %ymm5
    vmulpd  (%r9,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  32(%r9,%r11,8), %ymm5, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd  32(%rcx,%r11,8), %ymm5, %ymm5
    vmovupd %ymm5, 32(%rcx,%r11,8)
    addq    $8, %r11
    jmp     .L8
.L4:
    movq    %rdi, %rax
    andq    $-4, %rax
    cmpq    %rax, %r11
    jae     .Lsum
    vmovupd (%rdx,%r11,8), %ymm4
    vmulpd  (%r9,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)
    addq    $4, %r11
.Lsum:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.L1:
    cmpq    %rdi, %r11
    jae     .Lstore
    vmovsd  (%rdx,%r11,8), %xmm4
    vmulsd  (%r9,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  (%rcx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r11,8)
    incq    %r11
    jmp     .L1
.Lstore:
    vmovsd  %xmm2, (%r8)            # q[i]
    addq    $8, %r8
    addq    $8, %r10
    leaq    (%rdx,%rdi,8), %rdx     # next row of A
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
