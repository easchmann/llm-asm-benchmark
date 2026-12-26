/*
 * mm2 :  D = alpha * (A * B * C) + beta * D
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * Storage (row major):
 *   A   : ni x nk          element (i,k) at A[i*nk+k]
 *   B   : nk x nj          element (k,j) at B[k*nj+j]
 *   C   : nj x nl          element (j,l) at C[j*nl+l]
 *   D   : ni x nl          element (i,l) at D[i*nl+l]   (input + output)
 *   tmp : ni x nj          scratch, may hold alpha*A*B
 *
 * Algorithm:
 *   1) tmp = 0
 *   2) tmp[i][j] += (alpha*A[i][k]) * B[k][j]     (k loop)
 *   3) D = beta * D
 *   4) D[i][l]  += tmp[i][j] * C[j][l]            (j loop)
 *
 * Register conventions (SysV, no helper calls):
 *   r12 = ni   r13 = nj   r14 = nk   r15 = nl
 *   xmm10 = alpha, xmm11 = beta
 *   r8 = tmp, r9 = A, rbx = B (C and D loaded from the stack as needed)
 *   The outer loops over i are blocked (32 rows) to limit re-reading
 *   of B (phase 2) and C (phase 4) from memory.
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* scratch slot at -48(%rbp) */

        /* ---------------- arguments ---------------- */
        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        vmovapd %xmm0, %xmm10           /* alpha */
        vmovapd %xmm1, %xmm11           /* beta  */
        movq    16(%rbp), %rbx          /* B */
        movq    %rdi, -48(%rbp)         /* keep ni for the last phase */

        /* ============================================================
           1) tmp := 0            (ni*nj doubles, flat)
           ============================================================ */
        movq    %r12, %rax
        imulq   %r13, %rax              /* ni*nj */
        movq    %rax, %rdx
        shrq    $2, %rdx                /* number of 4-wide stores */
        andq    $3, %rax                /* tail elements */
        movq    %r8, %rsi
        vpxor   %ymm0, %ymm0, %ymm0
        testq   %rdx, %rdx
        je      .Lzv_end
.Lzv:
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        decq    %rdx
        jne     .Lzv
.Lzv_end:
        testq   %rax, %rax
        je      .Lzs_end
.Lzs:
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jne     .Lzs
.Lzs_end:

        /* ============================================================
           2) D := beta * D       (ni*nl doubles, flat)
           ============================================================ */
        movq    32(%rbp), %rsi          /* D */
        movq    %r12, %rax
        imulq   %r15, %rax              /* ni*nl */
        movq    %rax, %rdx
        shrq    $2, %rdx
        andq    $3, %rax
        vbroadcastsd %xmm11, %ymm0
        testq   %rdx, %rdx
        je      .Lbv_end
.Lbv:
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        decq    %rdx
        jne     .Lbv
.Lbv_end:
        testq   %rax, %rax
        je      .Lbs_end
.Lbs:
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm11, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jne     .Lbs
.Lbs_end:

        /* ============================================================
           3) tmp := alpha * (A*B)
              for i, for k:  tmp[i][j] += (alpha*A[i][k]) * B[k][j]
           ============================================================ */
        movq    %r8, %rdx               /* tmp row pointer */
        movq    %r9, %rdi               /* A row pointer   */
.LB_block:
        movq    %r12, %r9               /* rows still to do */
        movq    $32, %rax
        cmpq    %rax, %r9
        cmovg   %rax, %r9               /* rows in this block = min(32,left) */
.LB_i:
        movq    %rbx, %rsi              /* B row pointer = &B[0][0] */
        movq    %r14, %rcx              /* k counter = nk */
.LB_k:
        vmovsd  (%rdi), %xmm0           /* a = A[i][k]   */
        vmulsd  %xmm10, %xmm0, %xmm0    /* a *= alpha    */
        vbroadcastsd %xmm0, %ymm0       /* ymm0 = [a,a,a,a] */

        movq    %rdx, %rax              /* pointer into tmp row */
        movq    %rsi, %r10              /* pointer into B row   */
        movq    %r13, %r11
        shrq    $2, %r11                /* nvec = nj / 4 */
        cmpq    $4, %r11
        jb      .LB_rem
.LB_vec4:
        vmovupd      (%r10), %ymm2
        vmovupd   32(%r10), %ymm3
        vmovupd   64(%r10), %ymm4
        vmovupd   96(%r10), %ymm5
        vmulpd      %ymm0, %ymm2, %ymm2
        vmulpd      %ymm0, %ymm3, %ymm3
        vmulpd      %ymm0, %ymm4, %ymm4
        vmulpd      %ymm0, %ymm5, %ymm5
        vaddpd      (%rax), %ymm2, %ymm2
        vaddpd   32(%rax), %ymm3, %ymm3
        vaddpd   64(%rax), %ymm4, %ymm4
        vaddpd   96(%rax), %ymm5, %ymm5
        vmovupd     %ymm2,     (%rax)
        vmovupd     %ymm3,  32(%rax)
        vmovupd     %ymm4,  64(%rax)
        vmovupd     %ymm5,  96(%rax)
        addq    $128, %r10
        addq    $128, %rax
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .LB_vec4
.LB_rem:
        testq   %r11, %r11
        je      .LB_vend
.LB_vec1:
        vmovupd      (%r10), %ymm2
        vmulpd       %ymm0, %ymm2, %ymm2
        vaddpd       (%rax), %ymm2, %ymm2
        vmovupd      %ymm2,     (%rax)
        addq    $32, %r10
        addq    $32, %rax
        decq    %r11
        jne     .LB_vec1
.LB_vend:
        movq    %r13, %r11
        andq    $3, %r11                /* tail = nj % 4 */
        testq   %r11, %r11
        je      .LB_tail_end
.LB_tail:
        vmovsd       (%r10), %xmm2
        vmulsd        %xmm0, %xmm2, %xmm2
        vaddsd        (%rax), %xmm2, %xmm2
        vmovsd        %xmm2, (%rax)
        addq    $8, %r10
        addq    $8, %rax
        decq    %r11
        jne     .LB_tail
.LB_tail_end:
        addq    $8, %rdi                /* next A[i][k] */
        leaq    (%rsi,%r13,8), %rsi     /* next B row   */
        decq    %rcx
        jne     .LB_k
        leaq    (%rdx,%r13,8), %rdx     /* next tmp row */
        decq    %r9
        jne     .LB_i
        decq    %r12
        jne     .LB_block

        /* ============================================================
           4) D := D + tmp*C
              for i, for j:  D[i][l] += tmp[i][j] * C[j][l]
           ============================================================ */
        movq    -48(%rbp), %r12         /* ni */
        movq    24(%rbp), %rbx          /* C base */
        movq    32(%rbp), %r14          /* running D row pointer */
        /* r8 still holds the tmp base -> use as running tmp row pointer */
.LC_block:
        movq    %r12, %r9
        movq    $32, %rax
        cmpq    %rax, %r9
        cmovg   %rax, %r9               /* rows in this block */
.LC_i:
        movq    %r8, %rdi               /* tmp element pointer (over j) */
        movq    %r14, %rsi              /* start of the current D row   */
        movq    %rbx, %rax              /* C element pointer (over j,l) */
        movq    %r13, %rcx              /* j counter = nj */
.LC_j:
        vmovsd  (%rdi), %xmm0           /* t = tmp[i][j] */
        vbroadcastsd %xmm0, %ymm0       /* ymm0 = [t,t,t,t] */

        movq    %rsi, %rdx              /* pointer into the D row */
        movq    %r15, %r10
        shrq    $2, %r10                /* nvec = nl / 4 */
        cmpq    $4, %r10
        jb      .LC_rem
.LC_vec4:
        vmovupd      (%rax), %ymm2
        vmovupd   32(%rax), %ymm3
        vmovupd   64(%rax), %ymm4
        vmovupd   96(%rax), %ymm5
        vmulpd      %ymm0, %ymm2, %ymm2
        vmulpd      %ymm0, %ymm3, %ymm3
        vmulpd      %ymm0, %ymm4, %ymm4
        vmulpd      %ymm0, %ymm5, %ymm5
        vaddpd      (%rdx), %ymm2, %ymm2
        vaddpd   32(%rdx), %ymm3, %ymm3
        vaddpd   64(%rdx), %ymm4, %ymm4
        vaddpd   96(%rdx), %ymm5, %ymm5
        vmovupd     %ymm2,     (%rdx)
        vmovupd     %ymm3,  32(%rdx)
        vmovupd     %ymm4,  64(%rdx)
        vmovupd     %ymm5,  96(%rdx)
        addq    $128, %rax
        addq    $128, %rdx
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .LC_vec4
.LC_rem:
        testq   %r10, %r10
        je      .LC_vend
.LC_vec1:
        vmovupd      (%rax), %ymm2
        vmulpd       %ymm0, %ymm2, %ymm2
        vaddpd       (%rdx), %ymm2, %ymm2
        vmovupd      %ymm2,     (%rdx)
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r10
        jne     .LC_vec1
.LC_vend:
        movq    %r15, %r10
        andq    $3, %r10                /* tail = nl % 4 */
        testq   %r10, %r10
        je      .LC_tail_end
.LC_tail:
        vmovsd       (%rax), %xmm2
        vmulsd        %xmm0, %xmm2, %xmm2
        vaddsd        (%rdx), %xmm2, %xmm2
        vmovsd        %xmm2, (%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r10
        jne     .LC_tail
.LC_tail_end:
        addq    $8, %rdi                /* next tmp[i][j] */
        decq    %rcx
        jne     .LC_j
        leaq    (%r8,%r13,8), %r8       /* next tmp row */
        leaq    (%r14,%r15,8), %r14     /* next D row   */
        decq    %r9
        jne     .LC_i
        decq    %r12
        jne     .LC_block

        /* ---------------- epilogue ---------------- */
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
