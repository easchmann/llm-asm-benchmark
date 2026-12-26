    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 arguments:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
#
# Register allocation inside the function:
#   rdi = m, rsi = n, rcx = s, r8 = q, r9 = p, r10 = r
#   rbx = pointer to current row of A (A + i*m)
#   r11 = i (row index)
#   r12 = j (column index)
#   r13 = m rounded down to a multiple of 4 (vector trip count)
#   ymm0 = q vector accumulator, xmm1 = q scalar (tail) accumulator
#   ymm6 = constant zero, ymm7 = broadcast r[i]

bicg:
    movq    8(%rsp), %r10               # load 7th argument r before pushing
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r13
    andq    $-4, %r13                   # r13 = m & ~3

    /* s[0..m-1] = 0 */
    vxorpd  %ymm6, %ymm6, %ymm6
    xorl    %eax, %eax                  # j = 0
    testq   %r13, %r13
    jz      .Lzs_tail_test
.Lzs_vec:
    vmovupd %ymm6, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jb      .Lzs_vec
.Lzs_tail_test:
    cmpq    %rdi, %rax
    jae     .Lzs_done
.Lzs_tail:
    vmovsd  %xmm6, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzs_tail
.Lzs_done:

    /* outer loop over rows i = 0..n-1 */
    movq    %rdx, %rbx                  # rbx = &A[0][0]
    xorl    %r11d, %r11d                # i = 0
.Louter:
    vbroadcastsd (%r10,%r11,8), %ymm7   # ymm7 = r[i] in all lanes
    vxorpd  %ymm0, %ymm0, %ymm0         # q vector accumulator = 0
    vxorpd  %xmm1, %xmm1, %xmm1         # q scalar accumulator = 0
    xorl    %r12d, %r12d                # j = 0

    testq   %r13, %r13
    jz      .Lrow_tail_test
.Lrow_vec:                              # process 4 columns per iteration
    vmovupd (%rbx,%r12,8), %ymm2        # A[i][j..j+3]
    vmovupd (%r9,%r12,8), %ymm3         # p[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0         # qacc += A[i][j]*p[j]
    vmulpd  %ymm7, %ymm2, %ymm2         # r[i]*A[i][j]
    vmovupd (%rcx,%r12,8), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2         # s[j] += r[i]*A[i][j]
    vmovupd %ymm2, (%rcx,%r12,8)
    addq    $4, %r12
    cmpq    %r13, %r12
    jb      .Lrow_vec

.Lrow_tail_test:
    cmpq    %rdi, %r12
    jae     .Lrow_hsum
.Lrow_tail:                             # remaining columns, scalar
    vmovsd  (%rbx,%r12,8), %xmm2
    vmulsd  (%r9,%r12,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1         # qacc += A[i][j]*p[j]
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  (%rcx,%r12,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r12,8)        # s[j] += r[i]*A[i][j]
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Lrow_tail

.Lrow_hsum:                             # reduce ymm0 + xmm1 -> q[i]
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r11,8)         # q[i] = result

    leaq    (%rbx,%rdi,8), %rbx         # advance to next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Louter

    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
