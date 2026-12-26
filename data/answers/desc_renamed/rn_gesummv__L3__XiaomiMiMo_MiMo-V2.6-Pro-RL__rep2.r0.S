/*
 *  void combo_matvec(double *out, const double *Q, double b2, long n,
 *                    double *work, const double *P, double a1,
 *                    const double *xv);
 *
 *  System V AMD64 arguments:
 *      rdi = out,  rsi = Q,  xmm0 = b2,  rdx = n,
 *      rcx = work, r8  = P,  xmm1 = a1,  r9  = xv
 *
 *  Matrix layout is column-major: element (i,j) of an n x n matrix A is at
 *  A[j*n + i], i.e. a column is a contiguous run of n doubles and consecutive
 *  columns are 8*n bytes apart.
 *
 *  Computes  out = a1 * (P * xv) + b2 * (Q * xv).
 *
 *  Strategy: because the matrices are column-major, the four rows i..i+3 of
 *  one column j occupy 4 contiguous doubles, so a single 32-byte load gives
 *  both P and Q column pieces together with a broadcast of xv[j].  We sweep
 *  the rows in blocks of four and keep both partial sums in registers while
 *  streaming over all columns.  Rows left over (n & 3) are handled by a
 *  scalar loop.  Nothing but `out` is written.
 */

        .text
        .p2align 4
        .globl  combo_matvec
        .type   combo_matvec, @function
combo_matvec:
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp

        /* broadcast a1 and b2 over all four lanes            */
        vmovsd          %xmm1, (%rsp)           /* a1        */
        vmovsd          %xmm0, 8(%rsp)          /* b2        */
        vbroadcastsd    (%rsp), %ymm14          /* ymm14 = a1 */
        vbroadcastsd    8(%rsp), %ymm15         /* ymm15 = b2 */

        mov     %rdx, %r12                      /* r12 = n          */
        test    %r12, %r12
        jle     .Ldone

        mov     %r12, %r13
        shl     $3, %r13                        /* r13 = 8*n (col stride) */

        /* ---------- main loop: blocks of 4 rows ---------- */
        mov     %r12, %r15
        shr     $2, %r15                        /* number of 4-row blocks */
        test    %r15, %r15
        jz      .Lscalar_rows

        .p2align 4
.Lblock4:
        vxorpd  %ymm6, %ymm6, %ymm6             /* accA = P*xv part  */
        vxorpd  %ymm7, %ymm7, %ymm7             /* accB = Q*xv part  */

        mov     %r8, %r10                       /* scan pointer into P  */
        mov     %rsi, %r11                      /* scan pointer into Q  */
        mov     %r9, %rcx                       /* scan pointer into xv */
        mov     %r12, %rdx                      /* column counter = n   */

        .p2align 4
.Lcol4:
        vbroadcastsd    (%rcx), %ymm3           /* ymm3 = xv[j]        */
        vmovupd         (%r10), %ymm0           /* P[j*n + i .. i+3]   */
        vmovupd         (%r11), %ymm1           /* Q[j*n + i .. i+3]   */
        vmulpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm6, %ymm6
        vaddpd  %ymm1, %ymm7, %ymm7
        add     %r13, %r10                      /* next column of P */
        add     %r13, %r11                      /* next column of Q */
        add     $8, %rcx                        /* next element of xv */
        dec     %rdx
        jnz     .Lcol4

        /* out[i..i+3] = a1*accA + b2*accB                  */
        vmulpd  %ymm6, %ymm14, %ymm6
        vmulpd  %ymm7, %ymm15, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, (%rdi)

        add     $32, %rdi                       /* next output row block */
        add     $32, %r8                        /* next P row block      */
        add     $32, %rsi                       /* next Q row block      */
        dec     %r15
        jnz     .Lblock4

        /* ---------- leftover rows (n & 3) ---------- */
.Lscalar_rows:
        mov     %r12, %r14
        and     $3, %r14
        test    %r14, %r14
        jz      .Ldone

        .p2align 4
.Lrow1:
        vxorpd  %xmm0, %xmm0, %xmm0             /* accA */
        vxorpd  %xmm1, %xmm1, %xmm1             /* accB */
        mov     %r8, %r10
        mov     %rsi, %r11
        mov     %r9, %rcx
        mov     %r12, %rdx

        .p2align 4
.Lcol1:
        vmovsd  (%rcx), %xmm2                   /* xv[j]       */
        vmovsd  (%r10), %xmm3                   /* P[j*n + i]  */
        vmovsd  (%r11), %xmm4                   /* Q[j*n + i]  */
        vmulsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm1, %xmm1
        add     %r13, %r10
        add     %r13, %r11
        add     $8, %rcx
        dec     %rdx
        jnz     .Lcol1

        vmulsd  %xmm14, %xmm0, %xmm0            /* a1 * accA */
        vmulsd  %xmm15, %xmm1, %xmm1            /* b2 * accB */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        add     $8, %rdi
        add     $8, %r8
        add     $8, %rsi
        dec     %r14
        jnz     .Lrow1

.Ldone:
        vzeroupper
        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        ret
        .size   combo_matvec, .-combo_matvec

        .section        .note.GNU-stack,"",@progbits
