    .text
    .globl  bicg
    .type   bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10           # r
    movq    %rdi, %r11
    andq    $-4, %r11               # m rounded down to multiple of 4

    # ---- s[0..m) = 0.0 ----
    vxorpd  %ymm7, %ymm7, %ymm7
    xorl    %eax, %eax
.Lzero_vec:
    cmpq    %r11, %rax
    jae     .Lzero_tail
    vmovupd %ymm7, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jae     .Lzero_done
    vmovsd  %xmm7, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail
.Lzero_done:

    # ---- outer loop over rows i ----
.Louter:
    vbroadcastsd (%r10), %ymm0      # r[i] in all lanes
    vxorpd  %xmm1, %xmm1, %xmm1     # q accumulator = 0.0
    xorl    %eax, %eax              # j = 0

.Linner_vec:
    cmpq    %r11, %rax
    jae     .Linner_tail
    vmovupd (%rdx,%rax,8), %ymm2    # A[i*m + j .. j+3]
    # s[j] = s[j] + r[i]*A
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    # products A*p, then add sequentially in order
    vmulpd  (%r9,%rax,8), %ymm2, %ymm4
    vaddsd  %xmm4, %xmm1, %xmm1             # + lane 0
    vpermilpd $1, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1             # + lane 1
    vextractf128 $1, %ymm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1             # + lane 2
    vpermilpd $1, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1             # + lane 3
    addq    $4, %rax
    jmp     .Linner_vec

.Linner_tail:
    cmpq    %rdi, %rax
    jae     .Linner_done
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    incq    %rax
    jmp     .Linner_tail

.Linner_done:
    vmovsd  %xmm1, (%r8)            # q[i]
    addq    $8, %r8
    addq    $8, %r10
    leaq    (%rdx,%rdi,8), %rdx     # next row of A
    decq    %rsi
    jnz     .Louter

    vzeroupper
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
