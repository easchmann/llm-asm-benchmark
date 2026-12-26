# ------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp,
#          const double *A, const double *B, const double *C,
#          double *D);
#
#   D = alpha * A * B * C + beta * D        (row-major matrices)
#
#     A  : ni x nk      B : nk x nj      C : nj x nl
#     D  : ni x nl      tmp : ni x nj (scratch)
#
# Method
#   stage 1 :  tmp = alpha * (A*B)        (ni*nk*nj flops)
#   stage 2 :  D   = tmp*C + beta*D       (ni*nj*nl flops)
#
# The inner loops are vectorised over the element index of the
# contiguous (row) dimension: j for stage 1 and l for stage 2.
# SSE2/AVX/AVX2 only (no FMA, no AVX-512), no external calls.
#
# Frame (only private data, nothing is ever aliased):
#      0(%rsp) ni    8(%rsp) nj   16(%rsp) nk   24(%rsp) nl
#     32(%rsp) tmp  40(%rsp) A   48(%rsp) B    56(%rsp) C
#     64(%rsp) D
# ------------------------------------------------------------------

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $80, %rsp

        movq    %rdi,  0(%rsp)              # ni
        movq    %rsi,  8(%rsp)              # nj
        movq    %rdx, 16(%rsp)              # nk
        movq    %rcx, 24(%rsp)              # nl
        movq    %r8,  32(%rsp)              # tmp
        movq    %r9,  40(%rsp)              # A
        movq    136(%rsp), %rax             # B  (stack argument 1)
        movq    %rax, 48(%rsp)
        movq    144(%rsp), %rax             # C  (stack argument 2)
        movq    %rax, 56(%rsp)
        movq    152(%rsp), %rax             # D  (stack argument 3)
        movq    %rax, 64(%rsp)

        vbroadcastsd %xmm0, %ymm7           # ymm7 = alpha

# ==================================================================
#  stage 1 :  tmp = alpha * (A * B)
#
#    for (i) for (j += 8) { s0 = s1 = 0;
#                for (k) { a = A[i][k];
#                          s0 += a*B[k][j..j+3];
#                          s1 += a*B[k][j+4..j+7]; }
#                tmp[i][j..j+7] = alpha * s0/s1; }
#    then the remaining (nj & 7) columns scalar.
# ==================================================================
.Lstage1:
        movq     0(%rsp), %r15              # i counter
        testq    %r15, %r15
        jle      .Lstage2
        movq     8(%rsp), %rbp              # nj
        movq    16(%rsp), %r12              # nk
        movq    32(%rsp), %r13              # tmp row pointer
        movq    40(%rsp), %r14              # A row pointer

.Li1:
        movq    %rbp, %r10
        andq    $-8, %r10                   # nj & ~7
        shlq    $3,  %r10                   # byte length of the vector part
        xorl    %r11d, %r11d                # byte offset of j inside the row

.Lb1:   cmpq    %r10, %r11
        jae     .Lt1
        vxorpd  %ymm2, %ymm2, %ymm2         # s0 = 0
        vxorpd  %ymm3, %ymm3, %ymm3         # s1 = 0
        movq    48(%rsp), %r8               # B + j  (walks down the k rows)
        addq    %r11, %r8
        movq    %r14, %rax                  # A + i*nk  (steps +8 per k)
        movq    %r12, %rcx                  # k counter

.Lk1:
        vbroadcastsd (%rax), %ymm0          # a = A[i][k]
        vmovupd  (%r8), %ymm1
        vmulpd   %ymm0, %ymm1, %ymm1
        vaddpd   %ymm1, %ymm2, %ymm2        # s0 += a * B[k][j .. j+3]
        vmovupd  32(%r8), %ymm1
        vmulpd   %ymm0, %ymm1, %ymm1
        vaddpd   %ymm1, %ymm3, %ymm3        # s1 += a * B[k][j+4 .. j+7]
        leaq    (%r8,%rbp,8), %r8           # next row of B
        addq    $8, %rax                    # next k
        decq    %rcx
        jne     .Lk1

        vmulpd  %ymm7, %ymm2, %ymm2         # *= alpha
        vmulpd  %ymm7, %ymm3, %ymm3
        vmovupd %ymm2, (%r13,%r11)
        vmovupd %ymm3, 32(%r13,%r11)
        addq    $64, %r11
        jmp     .Lb1

        # scalar tail : j = (nj & ~7) .. nj-1
.Lt1:
        movq    %rbp, %r9
        andq    $-8, %r9
.Lj1:
        cmpq    %rbp, %r9
        jae     .Ln1
        vxorpd  %xmm2, %xmm2, %xmm2         # s = 0
        movq    48(%rsp), %r8               # B + j
        leaq    (%r8,%r9,8), %r8
        movq    %r14, %rax
        movq    %r12, %rcx
.Lk1t:
        vmovsd  (%rax), %xmm0
        vmulsd  (%r8), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2
        leaq    (%r8,%rbp,8), %r8
        addq    $8, %rax
        decq    %rcx
        jne     .Lk1t
        vmulsd  %xmm7, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%r9,8)
        incq    %r9
        jmp     .Lj1

.Ln1:
        leaq    (%r14,%r12,8), %r14         # next row of A
        leaq    (%r13,%rbp,8), %r13         # next row of tmp
        decq    %r15
        jne     .Li1

# ==================================================================
#  stage 2 :  D = tmp*C + beta*D
#
#    for (i) for (l += 8) { s0 = s1 = 0;
#                for (j) { t = tmp[i][j];
#                          s0 += t*C[j][l..l+3];
#                          s1 += t*C[j][l+4..l+7]; }
#                D[i][l..l+7] = beta*D[i][l..l+7] + s0/s1; }
#    beta == 0 is handled with an overwrite (D is not read).
# ==================================================================
.Lstage2:
        movq     0(%rsp), %r15              # i counter
        testq    %r15, %r15
        jle      .Ldone
        movq     8(%rsp), %rbp              # nj
        movq    24(%rsp), %r12              # nl
        movq    32(%rsp), %r13              # tmp row pointer
        movq    64(%rsp), %r14              # D row pointer

        vxorpd  %xmm10, %xmm10, %xmm10
        vucomisd %xmm10, %xmm1              # beta == 0 ?
        xorl     %ebx, %ebx
        setne    %bl                        # ebx = 0  <=>  beta == 0
        vbroadcastsd %xmm1, %ymm7           # ymm7 = beta

.Li2:
        movq    %r12, %r10
        andq    $-8, %r10                   # nl & ~7
        shlq    $3,  %r10                   # byte length of the vector part
        xorl    %r11d, %r11d                # byte offset of l inside the row

.Lb2:   cmpq    %r10, %r11
        jae     .Lt2
        vxorpd  %ymm2, %ymm2, %ymm2         # s0 = 0
        vxorpd  %ymm3, %ymm3, %ymm3         # s1 = 0
        movq    56(%rsp), %r8               # C + l  (walks down the j rows)
        addq    %r11, %r8
        movq    %r13, %rax                  # tmp[i][j]
        movq    %rbp, %rcx                  # j counter

.Lj2:
        vbroadcastsd (%rax), %ymm0          # t = tmp[i][j]
        vmovupd  (%r8), %ymm1
        vmulpd   %ymm0, %ymm1, %ymm1
        vaddpd   %ymm1, %ymm2, %ymm2        # s0 += t * C[j][l .. l+3]
        vmovupd  32(%r8), %ymm1
        vmulpd   %ymm0, %ymm1, %ymm1
        vaddpd   %ymm1, %ymm3, %ymm3        # s1 += t * C[j][l+4 .. l+7]
        leaq    (%r8,%r12,8), %r8           # next row of C
        addq    $8, %rax
        decq    %rcx
        jne     .Lj2

        testl   %ebx, %ebx
        je      .Lst2a                      # beta == 0 : overwrite D
        vmovupd (%r14,%r11), %ymm4
        vmulpd  %ymm7, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm4, %ymm2
        vmovupd 32(%r14,%r11), %ymm5
        vmulpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm3, %ymm5, %ymm3
.Lst2a:
        vmovupd %ymm2, (%r14,%r11)
        vmovupd %ymm3, 32(%r14,%r11)
        addq    $64, %r11
        jmp     .Lb2

        # scalar tail : l = (nl & ~7) .. nl-1
.Lt2:
        movq    %r12, %r9
        andq    $-8, %r9
.Ll2:
        cmpq    %r12, %r9
        jae     .Ln2
        vxorpd  %xmm2, %xmm2, %xmm2         # s = 0
        movq    56(%rsp), %r8               # C + l
        leaq    (%r8,%r9,8), %r8
        movq    %r13, %rax
        movq    %rbp, %rcx
.Lj2t:
        vmovsd  (%rax), %xmm0
        vmulsd  (%r8), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2
        leaq    (%r8,%r12,8), %r8
        addq    $8, %rax
        decq    %rcx
        jne     .Lj2t
        testl   %ebx, %ebx
        je      .Lst2b
        vmovsd  (%r14,%r9,8), %xmm4
        vmulsd  %xmm7, %xmm4, %xmm4
        vaddsd  %xmm2, %xmm4, %xmm2
.Lst2b:
        vmovsd  %xmm2, (%r14,%r9,8)
        incq    %r9
        jmp     .Ll2

.Ln2:
        leaq    (%r13,%rbp,8), %r13         # next row of tmp
        leaq    (%r14,%r12,8), %r14         # next row of D
        decq    %r15
        jne     .Li2

# ==================================================================
        .Ldone:
        vzeroupper
        addq    $80, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
