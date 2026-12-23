/*  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D);
 *
 *  tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)          (A: ni x nk, B: nk x nj, tmp: ni x nj)
 *  D(i,j)   = beta * D(i,j) + sum_k tmp(i,k)*C(k,j) (C: nj x nl, D: ni x nl)
 *
 *  All matrices are row-major.  Arithmetic order mirrors the C reference
 *  exactly (sums accumulate over k from 0 upward starting at 0).
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* System V entry:
             rdi=ni  rsi=nj  rdx=nk  rcx=nl
             xmm0=alpha  xmm1=beta
             r8=tmp  r9=A   and on the entry stack: 8=B, 16=C, 24=D
           after the six pushes above:
             56(%rsp)=B   64(%rsp)=C   72(%rsp)=D                       */
        movq    %rdi, %rbp              /* ni */
        movq    %rsi, %rbx              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  %r12              /* tmp base */
        movq    %r9,  %r13              /* A base   */
        vmovapd %xmm0, %xmm12           /* alpha    */
        vmovapd %xmm1, %xmm13           /* beta     */

        /* =========================================================
           Phase 1:  tmp(i,*) = alpha * ( A(i,*) * B )
           ========================================================= */
        movq    %r12, %r10              /* tmp row pointer */
        movq    %r13, %r11              /* A pointer (walks rows in order) */
        movq    %rbp, %rdi              /* i counter = ni */

.Lp1_row:
        /* ---- zero the tmp row (nj doubles) ---- */
        movq    %r10, %rsi
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rbx, %rcx
        movq    %rcx, %rdx
        shrq    $2, %rdx                /* nj/4  */
        jz      .Lp1_zero_tail
.Lp1_zero_vec:
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        decq    %rdx
        jnz     .Lp1_zero_vec
.Lp1_zero_tail:
        andq    $3, %rcx                /* nj%4  */
        jz      .Lp1_zero_done
.Lp1_zero_scalar:
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lp1_zero_scalar
.Lp1_zero_done:

        /* ---- accumulate sum_k A(i,k) * B(k,*) ---- */
        movq    56(%rsp), %r8           /* B row pointer (running) */
        movq    %r14, %r9               /* k counter = nk */

.Lp1_k:
        vmovsd  (%r11), %xmm0           /* A(i,k) */
        vbroadcastsd %xmm0, %ymm0       /* broadcast */

        movq    %r10, %rsi              /* tmp row */
        movq    %r8,  %rax              /* B row   */
        movq    %rbx, %rcx
        movq    %rcx, %rdx
        shrq    $2, %rdx
        jz      .Lp1_acc_tail
.Lp1_acc_vec:
        vmovupd (%rsi), %ymm1
        vmovupd (%rax), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rax
        decq    %rdx
        jnz     .Lp1_acc_vec
.Lp1_acc_tail:
        andq    $3, %rcx
        jz      .Lp1_acc_done
.Lp1_acc_scalar:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rax
        decq    %rcx
        jnz     .Lp1_acc_scalar
.Lp1_acc_done:

        addq    $8, %r11                /* next element of row i of A */
        leaq    (%r8,%rbx,8), %r8       /* next row of B (stride nj)  */
        decq    %r9
        jnz     .Lp1_k

        /* ---- tmp row *= alpha ---- */
        movq    %r10, %rsi
        vbroadcastsd %xmm12, %ymm0
        movq    %rbx, %rcx
        movq    %rcx, %rdx
        shrq    $2, %rdx
        jz      .Lp1_scl_tail
.Lp1_scl_vec:
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        decq    %rdx
        jnz     .Lp1_scl_vec
.Lp1_scl_tail:
        andq    $3, %rcx
        jz      .Lp1_scl_done
.Lp1_scl_scalar:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm12, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lp1_scl_scalar
.Lp1_scl_done:

        leaq    (%r10,%rbx,8), %r10     /* next tmp row (stride nj) */
        decq    %rdi
        jnz     .Lp1_row

        /* =========================================================
           Phase 2:  D(i,*) = beta * D(i,*) + ( tmp(i,*) * C )
           the k loop here runs over nj (columns of tmp = rows of C)
           ========================================================= */
        movq    %r12, %r10              /* tmp row pointer */
        movq    72(%rsp), %r13          /* D row pointer   */
        movq    %rbp, %rdi              /* i counter = ni  */

.Lp2_row:
        movq    64(%rsp), %r14          /* C base */
        movq    %r13, %rcx              /* D column pointer (running) */
        movq    %r14, %rdx              /* C column pointer (running) */

        /* ---- 16 columns per block (4 accumulator vectors) ---- */
        movq    %r15, %r11
        andq    $-16, %r11              /* nl & ~15 */
        jz      .Lp2_4wide

.Lp2_16:
        vpxor   %ymm8,  %ymm8,  %ymm8
        vpxor   %ymm9,  %ymm9,  %ymm9
        vpxor   %ymm10, %ymm10, %ymm10
        vpxor   %ymm11, %ymm11, %ymm11

        movq    %r10, %rsi              /* tmp row   */
        movq    %rdx, %rax              /* C block   */
        movq    %rbx, %r9               /* k = nj    */

.Lp2_16k:
        vmovsd  (%rsi), %xmm0
        vbroadcastsd %xmm0, %ymm0
        vmovupd (%rax), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm8, %ymm8
        vmovupd 32(%rax), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm9, %ymm9
        vmovupd 64(%rax), %ymm3
        vmulpd  %ymm3, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm10, %ymm10
        vmovupd 96(%rax), %ymm4
        vmulpd  %ymm4, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm11, %ymm11
        addq    $8, %rsi
        leaq    (%rax,%r15,8), %rax     /* next row of C (stride nl) */
        decq    %r9
        jnz     .Lp2_16k

        /* D(block) = beta*D(block) + accumulator */
        vbroadcastsd %xmm13, %ymm0
        vmovupd (%rcx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)
        vmovupd 32(%rcx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm9, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx)
        vmovupd 64(%rcx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm10, %ymm1, %ymm1
        vmovupd %ymm1, 64(%rcx)
        vmovupd 96(%rcx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm11, %ymm1, %ymm1
        vmovupd %ymm1, 96(%rcx)

        addq    $128, %rcx
        addq    $128, %rdx
        subq    $16, %r11
        jnz     .Lp2_16

        /* ---- leftover 4 wide blocks ---- */
.Lp2_4wide:
        movq    %r15, %r11
        andq    $15, %r11
        shrq    $2, %r11                /* (nl % 16) / 4 */
        jz      .Lp2_scalar

.Lp2_4:
        vpxor   %ymm8, %ymm8, %ymm8
        movq    %r10, %rsi
        movq    %rdx, %rax
        movq    %rbx, %r9

.Lp2_4k:
        vmovsd  (%rsi), %xmm0
        vbroadcastsd %xmm0, %ymm0
        vmovupd (%rax), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm8, %ymm8
        addq    $8, %rsi
        leaq    (%rax,%r15,8), %rax
        decq    %r9
        jnz     .Lp2_4k

        vbroadcastsd %xmm13, %ymm0
        vmovupd (%rcx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)

        addq    $32, %rcx
        addq    $32, %rdx
        decq    %r11
        jnz     .Lp2_4

        /* ---- remaining scalar columns (nl % 4) ---- */
.Lp2_scalar:
        movq    %r15, %r11
        andq    $3, %r11
        jz      .Lp2_row_done

.Lp2_col:
        vxorpd  %xmm0, %xmm0, %xmm0     /* s = 0 */
        movq    %r10, %rsi
        movq    %rdx, %rax
        movq    %rbx, %r9

.Lp2_colk:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rax), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        leaq    (%rax,%r15,8), %rax
        decq    %r9
        jnz     .Lp2_colk

        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm13, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)

        addq    $8, %rcx
        addq    $8, %rdx
        decq    %r11
        jnz     .Lp2_col

.Lp2_row_done:
        leaq    (%r10,%rbx,8), %r10     /* next tmp row (stride nj) */
        leaq    (%r13,%r15,8), %r13     /* next D row   (stride nl) */
        decq    %rdi
        jnz     .Lp2_row

        /* ---------------- epilogue ---------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
