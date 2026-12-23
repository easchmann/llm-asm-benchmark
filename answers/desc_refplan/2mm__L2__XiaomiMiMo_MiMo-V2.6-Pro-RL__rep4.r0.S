/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C, double *D)
 *
 * D = alpha * A * B * C + beta * D,  tmp (ni x nj) is scratch for alpha*A*B.
 * All matrices are row-major. System V AMD64 ABI, GNU assembler (AT&T syntax).
 */

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack args: after 6 pushes, B at 56(%rsp), C at 64(%rsp), D at 72(%rsp) */
        movq    56(%rsp), %r10              /* r10 = B */
        movq    64(%rsp), %r11              /* r11 = C */
        movq    72(%rsp), %r12              /* r12 = D */

        /* ================== Phase 1: tmp = alpha * A * B ================== */
        movq    %r9, %r14                   /* r14 = row i of A   (byte ptr) */
        movq    %r8, %r13                   /* r13 = row i of tmp (byte ptr) */
        movq    %rsi, %r9
        andq    $-4, %r9                    /* r9 = nj & -4 : vector length  */

        xorq    %rbx, %rbx                  /* rbx = i = 0 */
.Lrow1:
        /* ---- clear row i of tmp (its incoming contents are undefined) ---- */
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rax, %rax
        cmpq    %r9, %rax
        jae     .Lz1_tail
.Lz1_vec:
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lz1_vec
.Lz1_tail:
        cmpq    %rsi, %rax
        jae     .Lz1_done
.Lz1_s:
        movq    $0, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lz1_s
.Lz1_done:

        xorq    %rbp, %rbp                  /* rbp = k = 0 */
        movq    %r10, %r15                  /* r15 = row k of B */
.Lk1:
        /* s = alpha * A[i][k], broadcast over the vector */
        vmovsd  (%r14,%rbp,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax
        cmpq    %r9, %rax
        jae     .Lk1_tail
.Lk1_vec:
        vmovupd (%r15,%rax,8), %ymm5        /* B[k][j .. j+3]   */
        vmovupd (%r13,%rax,8), %ymm6        /* tmp[i][j .. j+3] */
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lk1_vec
.Lk1_tail:
        cmpq    %rsi, %rax
        jae     .Lk1_td
.Lk1_s:
        vmovsd  (%r15,%rax,8), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  (%r13,%rax,8), %xmm5, %xmm6
        vmovsd  %xmm6, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lk1_s
.Lk1_td:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15         /* next row of B: stride 8*nj */
        cmpq    %rdx, %rbp                  /* k < nk ? */
        jb      .Lk1

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13         /* next row of tmp: stride 8*nj */
        leaq    (%r14,%rdx,8), %r14         /* next row of A:   stride 8*nk */
        cmpq    %rdi, %rbx                  /* i < ni ? */
        jb      .Lrow1

        /* ================== Phase 2: D = beta*D + tmp*C ================== */
        vbroadcastsd %xmm1, %ymm3           /* ymm3 = beta broadcast */
        movq    %rcx, %r9
        andq    $-4, %r9                    /* r9 = nl & -4 : vector length */

        xorq    %rbx, %rbx                  /* rbx = i = 0 */
        movq    %r8, %r13                   /* r13 = row i of tmp */
        movq    %r12, %r14                  /* r14 = row i of D   */
.Lrow2:
        /* ---- D[i][*] *= beta ---- */
        xorq    %rax, %rax
        cmpq    %r9, %rax
        jae     .Lb_tail
.Lb_vec:
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lb_vec
.Lb_tail:
        cmpq    %rcx, %rax
        jae     .Lb_done
.Lb_s:
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lb_s
.Lb_done:

        xorq    %rbp, %rbp                  /* rbp = j = 0 */
        movq    %r11, %r15                  /* r15 = row j of C */
.Lj2:
        /* broadcast tmp[i][j] */
        vmovsd  (%r13,%rbp,8), %xmm2
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax
        cmpq    %r9, %rax
        jae     .Lj_tail
.Lj_vec:
        vmovupd (%r15,%rax,8), %ymm5        /* C[j][l .. l+3] */
        vmovupd (%r14,%rax,8), %ymm6        /* D[i][l .. l+3] */
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lj_vec
.Lj_tail:
        cmpq    %rcx, %rax
        jae     .Lj_td
.Lj_s:
        vmovsd  (%r15,%rax,8), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  (%r14,%rax,8), %xmm5, %xmm6
        vmovsd  %xmm6, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lj_s
.Lj_td:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15         /* next row of C: stride 8*nl */
        cmpq    %rsi, %rbp                  /* j < nj ? */
        jb      .Lj2

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13         /* next row of tmp: stride 8*nj */
        leaq    (%r14,%rcx,8), %r14         /* next row of D:   stride 8*nl */
        cmpq    %rdi, %rbx                  /* i < ni ? */
        jb      .Lrow2

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
