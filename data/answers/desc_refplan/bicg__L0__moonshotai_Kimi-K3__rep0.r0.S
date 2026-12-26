    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m,      %rdi
#           long n,      %rsi
#           const double *A,  %rdx
#           double *s,   %rcx
#           double *q,   %r8
#           const double *p,  %r9
#           const double *r)  8(%rsp) -> %r10
#
# A is n x m, row-major: A[i*m + j].
#   q[i] = sum_j A[i*m+j] * p[j]
#   s[j] = sum_i r[i] * A[i*m+j]

bicg:
    movq    8(%rsp), %r10           # r
    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = m & -4 (vector trip count)

    /* ---- clear s[0..m) ---- */
    xorl    %eax, %eax              # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # zeros
    cmpq    %r11, %rax
    jae     .Lclr_tail_test
.Lclr_vec:
    vmovups %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lclr_vec
.Lclr_tail_test:
    cmpq    %rdi, %rax
    jae     .Lclr_done
.Lclr_tail:
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lclr_tail
.Lclr_done:

    /* ---- row loop: rsi counts down from n ---- */
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # q accumulator
    vbroadcastsd (%r10), %ymm3      # r[i] in all lanes
    xorl    %eax, %eax              # j = 0
    cmpq    %r11, %rax
    jae     .Lvec_done
.Lvec:
    vmovups (%rdx,%rax,8), %ymm4    # A[i][j..j+3]
    vmovups (%r9,%rax,8), %ymm5     # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # q += A*p

    vmovups (%rcx,%rax,8), %ymm1    # s[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4     # A * r[i]
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovups %ymm1, (%rcx,%rax,8)    # s += A*r[i]

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvec
.Lvec_done:

    /* reduce ymm2 to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2

    /* scalar tail for m % 4 columns */
    cmpq    %rdi, %rax
    jae     .Lsc_done
.Lsc:
    vmovsd  (%rdx,%rax,8), %xmm4    # A[i][j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # q += A*p

    vmulsd  %xmm3, %xmm4, %xmm4     # A * r[i]  (xmm3 low lane = r[i])
    vmovsd  (%rcx,%rax,8), %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)    # s += A*r[i]

    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lsc
.Lsc_done:

    vmovsd  %xmm2, (%r8)            # q[i] = dot product

    leaq    (%rdx,%rdi,8), %rdx     # A += m (next row)
    addq    $8, %r10                # r++
    addq    $8, %r8                 # q++
    subq    $1, %rsi
    jne     .Lrow

    vzeroupper
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
