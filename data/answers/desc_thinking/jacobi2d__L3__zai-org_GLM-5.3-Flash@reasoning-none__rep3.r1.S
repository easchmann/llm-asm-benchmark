/* call-id: 344160 */
/*
 * jacobi2d.S -- 2-D Jacobi stencil kernel (Polybench "jacobi-2d" style).
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * C reference (row-major n x n matrices):
 *
 *     for (t = 0; t < tsteps; t++) {
 *         for (i = 1; i <= n-2; i++)
 *             for (j = 1; j <= n-2; j++)
 *                 B[i][j] = 0.2 * (A[i][j]   + A[i-1][j] + A[i+1][j] +
 *                                  A[i][j-1] + A[i][j+1]);
 *         for (i = 1; i <= n-2; i++)
 *             for (j = 1; j <= n-2; j++)
 *                 A[i][j] = 0.2 * (B[i][j]   + B[i-1][j] + B[i+1][j] +
 *                                  B[i][j-1] + B[i][j+1]);
 *     }
 *
 * Border rows/columns of both matrices keep their initial values.
 *
 * Implementation notes:
 *   - AVX (256-bit, 4 doubles per lane group).  All loads and stores use
 *     unaligned forms, so no alignment of A or B is assumed.
 *   - The last (n-2) % 4 interior columns of every row are handled by a
 *     scalar tail loop (AVX-512 mask stores are not available).
 *   - FP operations are performed in exactly the order of the C code
 *     (centre, up, down, left, right, then * 0.2), so results match the
 *     sequential loop bit-for-bit.
 *   - Callee-saved registers RBX, RBP, R12-R15 are pushed and popped in
 *     strict reverse order so all of them come back untouched.
 *   - No AVX-512, no function calls; n and tsteps are runtime arguments.
 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function

/*
 * STENCIL_PASS src, dst
 *
 * One full sweep:  dst[i][j] = 0.2 * (src[i][j] + src[i-1][j] + src[i+1][j] +
 *                                     src[i][j-1] + src[i][j+1])
 *                  for 1 <= i, j <= n-2.
 *
 * Entry state: %rdi = n, %rbp = 8*n (row stride in bytes).
 * Clobbers:    %r8, %r10, %r11, %r14, %r15, %rsi, %rdx, %rcx, %ymm0/%xmm0.
 *              %ymm15 (broadcast 0.2 constant) is only read.
 */
.macro  STENCIL_PASS src, dst

        /* Row pointers for the first interior row (i = 1), at column 1. */
        lea     8(\src), %r14                   /* up row    (i-1), col 1 */
        lea     8(\src,%rbp), %r11              /* mid row   (i),   col 1 */
        lea     8(\src,%rbp,2), %r8             /* down row  (i+1), col 1 */
        lea     8(\dst,%rbp), %r15              /* dst row   (i),   col 1 */

        mov     %rdi, %rsi
        sub     $2, %rsi                        /* rsi = n-2 interior rows/cols */
        mov     %rsi, %r10
        shr     $2, %r10                        /* r10 = (n-2)/4  full ymm chunks */
        mov     %rsi, %rdx
        and     $3, %rdx                        /* rdx = (n-2)%4  scalar tail     */

        test    %rsi, %rsi
        jz      9f                              /* defensive: no interior at all */

2:      /* -------------------- loop over interior rows i --------------- */
        mov     %r10, %rcx
        test    %rcx, %rcx
        jz      5f                              /* no full chunks in this row */

        .p2align 4
3:      /* ---------------- vector loop: 4 columns at a time ------------ */
        vmovupd (%r11), %ymm0                   /* centre : src[i]  [j .. j+3]  */
        vaddpd  (%r14), %ymm0, %ymm0            /* + up    : src[i-1][j .. j+3] */
        vaddpd  (%r8),  %ymm0, %ymm0            /* + down  : src[i+1][j .. j+3] */
        vaddpd  -8(%r11), %ymm0, %ymm0          /* + left  : src[i]  [j-1 .. j+2] */
        vaddpd  8(%r11), %ymm0, %ymm0           /* + right : src[i]  [j+1 .. j+4] */
        vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2                        */
        vmovupd %ymm0, (%r15)
        add     $32, %r11
        add     $32, %r14
        add     $32, %r8
        add     $32, %r15
        dec     %rcx
        jnz     3b

5:      /* ---------------- scalar tail: remaining 0..3 columns --------- */
        mov     %rdx, %rcx
        test    %rcx, %rcx
        jz      7f
6:
        vmovsd  (%r11), %xmm0                   /* centre */
        vaddsd  (%r14), %xmm0, %xmm0            /* + up   */
        vaddsd  (%r8),  %xmm0, %xmm0            /* + down */
        vaddsd  -8(%r11), %xmm0, %xmm0          /* + left */
        vaddsd  8(%r11), %xmm0, %xmm0           /* + right */
        vmulsd  %xmm15, %xmm0, %xmm0            /* * 0.2  */
        vmovsd  %xmm0, (%r15)
        add     $8, %r11
        add     $8, %r14
        add     $8, %r8
        add     $8, %r15
        dec     %rcx
        jnz     6b

7:      /*
         * All four pointers have now walked the interior columns of the row
         * and sit at column n-1.  Column 1 of the next row is +16 bytes.
         */
        add     $16, %r14
        add     $16, %r11
        add     $16, %r8
        add     $16, %r15
        dec     %rsi
        jnz     2b
9:
.endm

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 */
jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp                /* keep %rsp 16-byte aligned */

        mov     %rdi, %rbx              /* %rbx = tsteps (time loop counter) */
        mov     %rsi, %rdi              /* %rdi = n                          */
        mov     %rdx, %r12              /* %r12 = A                          */
        mov     %rcx, %r13              /* %r13 = B                          */
        mov     %rsi, %rbp
        shl     $3, %rbp                /* %rbp = 8*n : row stride in bytes  */

        vbroadcastsd .LCst(%rip), %ymm15

1:      /* ------------------------- time loop -------------------------- */
        STENCIL_PASS %r12, %r13                 /* B <- stencil(A) */
        STENCIL_PASS %r13, %r12                 /* A <- stencil(B) */
        dec     %rbx
        jnz     1b

        vzeroupper
        add     $8, %rsp
        /*
         * Pop in exact reverse order of the pushes:
         * push order was rbx, rbp, r12, r13, r14, r15,
         * so rbp must be restored BEFORE rbx (it was pushed after it).
         * Popping rbx first would restore the old value of rbp into rbx
         * and vice versa, corrupting both callee-saved registers.
         */
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

/* Scalar constant 0.2, broadcast into all four lanes of %ymm15. */
        .section .rodata
        .p2align 3
.LCst:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
