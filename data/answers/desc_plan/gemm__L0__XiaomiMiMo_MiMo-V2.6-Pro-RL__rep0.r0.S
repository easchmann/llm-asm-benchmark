/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * C := beta * C + alpha * (A * B)
 *   A : ni x nk, row-major
 *   B : nk x nj, row-major
 *   C : ni x nj, row-major, read and written
 * The three arrays never overlap. ni, nj, nk >= 1.
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 * AVX (VEX.256) + AVX2 broadcast used, no AVX-512, no FMA (keeps the
 * rounding identical to the reference: separate mul, mul, add).
 */

        .text
        .globl  gemm
        .type   gemm, @function

gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* keep %rsp 16-byte aligned    */

        /*   %rdi = ni, %rsi = nj, %rdx = nk
             %xmm0 = alpha, %xmm1 = beta
             %rcx = C, %r8 = A, %r9 = B                              */
        movq    %rsi, %r12              /* r12 = nj                     */
        movq    %rdx, %r13              /* r13 = nk                     */
        movq    %rcx, %rsi              /* rsi = c_row = C              */
        movq    %r8, %r14               /* r14 = a_row = A              */
        movq    %r9, %r15               /* r15 = B                      */

        leaq    (,%r12,8), %rbx         /* rbx = sB = 8*nj              */
        leaq    (,%r13,8), %rbp         /* rbp = sA = 8*nk              */

        vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha x 4             */
        vbroadcastsd %xmm1, %ymm1       /* ymm1 = beta  x 4             */

        /* tail mask for the last (nj & 3) columns, zero if no tail     */
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %r12, %r10
        andq    $3, %r10
        je      gemm_nomask
        leaq    gemm_mask_tab(%rip), %r11
        decq    %r10                    /* 0..2                         */
        salq    $5, %r10                /* x 32 bytes per table entry   */
        addq    %r10, %r11
        vmovdqu (%r11), %ymm7
gemm_nomask:

/* ---- loop over rows i = 0 .. ni-1 (count down in %rdi) -------------- */
gemm_row:
        leaq    (%rsi,%rbx), %r9        /* r9 = end of row i of C       */
        movq    %rsi, %rdx              /* rdx = C column-block ptr     */
        movq    %r15, %rcx              /* rcx = B column-block base    */

        movq    %r12, %r8               /* nj >> 3 chunks of 8 columns  */
        shrq    $3, %r8
        testq   %r8, %r8
        je      gemm_after8

/* ---- 8-column kernel (two independent 4-wide accumulators) --------- */
gemm_blk8:
        vmovupd (%rdx), %ymm5
        vmovupd 32(%rdx), %ymm6
        vmulpd  %ymm1, %ymm5, %ymm5     /* C = beta * C                 */
        vmulpd  %ymm1, %ymm6, %ymm6
        movq    %r14, %r10              /* a_ptr = A + i*sA             */
        movq    %rcx, %r11              /* b_ptr = B + j0*8             */
        movq    %r13, %rax              /* k = nk                       */
gemm_k8:
        vbroadcastsd (%r10), %ymm2      /* A[i][k]                      */
        vmulpd  %ymm0, %ymm2, %ymm2     /* alpha * A[i][k]              */
        vmovupd (%r11), %ymm3           /* B[k][j0..j0+3]               */
        vmovupd 32(%r11), %ymm4         /* B[k][j0+4..j0+7]             */
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm6, %ymm6
        addq    $8, %r10                /* next k on A                  */
        addq    %rbx, %r11              /* next k on B (+ sB)           */
        decq    %rax
        jnz     gemm_k8
        vmovupd %ymm5, (%rdx)
        vmovupd %ymm6, 32(%rdx)
        addq    $64, %rdx               /* next 8 columns               */
        addq    $64, %rcx
        decq    %r8
        jnz     gemm_blk8

/* ---- one 4-column block if (nj mod 8) >= 4 ------------------------- */
gemm_after8:
        movq    %r12, %r10
        andq    $7, %r10
        cmpq    $4, %r10
        jb      gemm_after4

        vmovupd (%rdx), %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5
        movq    %r14, %r10
        movq    %rcx, %r11
        movq    %r13, %rax
gemm_k4:
        vbroadcastsd (%r10), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        addq    $8, %r10
        addq    %rbx, %r11
        decq    %rax
        jnz     gemm_k4
        vmovupd %ymm5, (%rdx)
        addq    $32, %rdx
        addq    $32, %rcx

/* ---- masked tail of (nj & 3) columns, if any ----------------------- */
gemm_after4:
        movq    %r12, %r10
        andq    $3, %r10
        je      gemm_nextrow

        vmaskmovpd (%rdx), %ymm7, %ymm5 /* load only the live columns   */
        vmulpd  %ymm1, %ymm5, %ymm5
        movq    %r14, %r10
        movq    %rcx, %r11
        movq    %r13, %rax
gemm_kt:
        vbroadcastsd (%r10), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vmaskmovpd (%r11), %ymm7, %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        addq    $8, %r10
        addq    %rbx, %r11
        decq    %rax
        jnz     gemm_kt
        vmaskmovpd %ymm5, %ymm7, (%rdx) /* store only the live columns  */

/* ---- next row ----------------------------------------------------- */
gemm_nextrow:
        addq    %rbp, %r14              /* a_row += sA                  */
        addq    %rbx, %rsi              /* c_row += sB                  */
        decq    %rdi
        jnz     gemm_row

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .rodata
        .align  32
gemm_mask_tab:                          /* live low lanes: 1, 2, 3      */
        .quad   -1,  0,  0,  0
        .quad   -1, -1,  0,  0
        .quad   -1, -1, -1,  0

        .section .note.GNU-stack,"",@progbits
