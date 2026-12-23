/*
 *   trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B <- alpha * A^T * B ,  A is m x m unit lower triangular (implicit 1 on the
 *   diagonal, only the strictly lower entries A[k][i], k > i, are read), B is
 *   m x n.  Both matrices are row-major.  In place: B is overwritten.
 *
 *   result(i,j) = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 *   Output rows are processed with i increasing, so every row i is written only
 *   after all rows k > i (which it still needs as input) have been read.
 *
 *   x86-64 Linux, System V AMD64 ABI, GNU as, AT&T, AVX/AVX2 (no FMA, no AVX-512).
 *   No calls, no stack frame (only three callee-saved register pushes).
 *
 *   Register map
 *     rdi  rows left = m - i            r8   8*m  (A row stride, coeff. step)
 *     rsi  pout  = cursor in row i      r9   8*n  (B row stride, row stream step)
 *     rdx  pA    = &A[i][i]             r10  pa   = &A[k][i]
 *     rcx  pB0   = &B[i][0]             r11  pb   = &B[k][jt]
 *     r12  pend  = &B[i][n]             r13  mask table base
 *     r14  kcount = m - i - 1           rax  scratch / k counter
 *
 *   NOTE (fix to the plan): the plan gave rax two conflicting live roles
 *   (k counter and tail lane count).  The k count is therefore kept in the
 *   callee-saved r14, leaving rax free as scratch inside both inner loops.
 *
 *   NOTE (crash fix): the tail advances the column cursor by exactly the rows
 *   it has covered; the step is 32 bytes while at least 4 columns are left, and
 *   leaving the tail is decided by comparing pout with pend, so the 1..3 column
 *   remainder terminates the row without ever running past it (this used to
 *   overshoot and index the mask table out of bounds -> SIGSEGV).
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        leaq    0(,%rdi,8), %r8            /* r8 = 8*m                       */
        leaq    0(,%rsi,8), %r9            /* r9 = 8*n                       */
        vbroadcastsd %xmm0, %ymm14         /* ymm14 = (alpha,alpha,alpha,alpha) */
        leaq    mask_table(%rip), %r13
        /* rdi = m (rows left), rdx = A = pA(0), rcx = B = pB0(0) */

        .p2align 4
.Lrow:                                      /* for i = 0 .. m-1                */
        movq    %rdi, %r14
        decq    %r14                        /* kcount = m - i - 1              */
        movq    %rcx, %rsi                  /* pout = &B[i][0]                 */
        leaq    (%rcx,%r9), %r12            /* pend = &B[i][n]                 */

        /* ---- main loop: 16 columns per group (128 bytes) ---------------- */
        .p2align 4
.Lgroup:
        leaq    128(%rsi), %rax
        cmpq    %r12, %rax
        ja      .Ltail                      /* fewer than 16 columns left     */
        vmovupd (%rsi),      %ymm0          /* acc = B[i][jt..jt+15]          */
        vmovupd 32(%rsi),    %ymm1
        vmovupd 64(%rsi),    %ymm2
        vmovupd 96(%rsi),    %ymm3
        leaq    (%rdx,%r8),  %r10           /* pa = &A[i+1][i]                */
        leaq    (%rsi,%r9),  %r11           /* pb = &B[i+1][jt]               */
        movq    %r14, %rax
        testq   %rax, %rax
        jz      .Lgroup_scale
        .p2align 4
.Lgroup_k:                                  /* for k = i+1 .. m-1             */
        vbroadcastsd (%r10), %ymm12         /* ymm12 = A[k][i]                */
        vmovupd (%r11),      %ymm4          /* B[k][jt..jt+15]                */
        vmovupd 32(%r11),    %ymm7
        vmovupd 64(%r11),    %ymm8
        vmovupd 96(%r11),    %ymm9
        vmulpd  %ymm12, %ymm4,  %ymm4
        vmulpd  %ymm12, %ymm7,  %ymm7
        vmulpd  %ymm12, %ymm8,  %ymm8
        vmulpd  %ymm12, %ymm9,  %ymm9
        vaddpd  %ymm4,  %ymm0,  %ymm0
        vaddpd  %ymm7,  %ymm1,  %ymm1
        vaddpd  %ymm8,  %ymm2,  %ymm2
        vaddpd  %ymm9,  %ymm3,  %ymm3
        addq    %r8, %r10                   /* next A[k][i]                   */
        addq    %r9, %r11                   /* next row of B                  */
        decq    %rax
        jnz     .Lgroup_k
.Lgroup_scale:
        vmulpd  %ymm14, %ymm0, %ymm0        /* scale by alpha                 */
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        vmovupd %ymm0, (%rsi)               /* store back into B[i][jt..]     */
        vmovupd %ymm1, 32(%rsi)
        vmovupd %ymm2, 64(%rsi)
        vmovupd %ymm3, 96(%rsi)
        addq    $128, %rsi
        jmp     .Lgroup

        /* ---- tail: 1..15 remaining columns, masked ---------------------- */
        .p2align 4
.Ltail:
        movq    %r12, %rax
        subq    %rsi, %rax                  /* bytes still left in the row    */
        jz      .Lrow_done
        shrq    $3, %rax                    /* columns left  (>= 1)           */
        cmpq    $4, %rax
        jbe     .Ltail_lanes
        movq    $4, %rax
.Ltail_lanes:                               /* rax = lanes = min(4, left)     */
        shlq    $5, %rax                    /* table entries are 32 bytes     */
        vmovupd (%r13,%rax), %ymm6          /* lane mask for `lanes` doubles  */
        vmaskmovpd (%rsi), %ymm6, %ymm5     /* acc = B[i][jt..] (masked)      */
        leaq    (%rdx,%r8),  %r10           /* pa = &A[i+1][i]                */
        leaq    (%rsi,%r9),  %r11           /* pb = &B[i+1][jt]               */
        movq    %r14, %rax
        testq   %rax, %rax
        jz      .Ltail_scale
        .p2align 4
.Ltail_k:                                   /* for k = i+1 .. m-1             */
        vmaskmovpd (%r11), %ymm6, %ymm7     /* never touches masked lanes     */
        vbroadcastsd (%r10), %ymm12
        vmulpd  %ymm12, %ymm7, %ymm7
        vaddpd  %ymm7,  %ymm5, %ymm5
        addq    %r8, %r10
        addq    %r9, %r11
        decq    %rax
        jnz     .Ltail_k
.Ltail_scale:
        vmulpd  %ymm14, %ymm5, %ymm5
        vmaskmovpd %ymm5, %ymm6, (%rsi)     /* write only the valid lanes     */
        addq    $32, %rsi                   /* >= 4 columns were covered here */
        cmpq    %r12, %rsi                  /* row exhausted?                 */
        jae     .Lrow_done                  /* yes: 1..3 lanes were left      */
        jmp     .Ltail

        /* ---- next output row ------------------------------------------- */
        .p2align 4
.Lrow_done:
        addq    %r9, %rcx                   /* pB0 += 8*n                     */
        addq    %r8, %rdx
        addq    $8, %rdx                    /* pA  += 8*(m+1) = &A[i+1][i+1]  */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   trmm, .-trmm

        /* mask table: entry v (v = 0..4) enables the first v lanes of a
           4-double vector; vmaskmovpd uses the sign bit of each 64-bit
           element as the enable bit.  32-byte aligned, entries 32 bytes wide. */
        .section .rodata
        .p2align 5
mask_table:
        .quad 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000
        .quad 0x8000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000
        .quad 0x8000000000000000, 0x8000000000000000, 0x0000000000000000, 0x0000000000000000
        .quad 0x8000000000000000, 0x8000000000000000, 0x8000000000000000, 0x0000000000000000
        .quad 0x8000000000000000, 0x8000000000000000, 0x8000000000000000, 0x8000000000000000

        .section .note.GNU-stack,"",@progbits
