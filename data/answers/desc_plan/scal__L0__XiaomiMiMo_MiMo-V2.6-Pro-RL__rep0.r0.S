/*
 * void scal(long n, double a, double *x);
 *
 *   for (long i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 ABI:
 *   %rdi = n   (long)
 *   %xmm0 = a  (double)
 *   %rsi = x   (double *)
 *
 * Strategy: 4-wide AVX (256-bit) main loop, then a strict, non-overlapping
 * tail of exactly (n mod 4) elements handled as a 2-wide (128-bit) pass plus
 * at most one scalar element.  Every touched index is < n, so a buffer of
 * exactly n doubles is never overrun, and no padding is assumed.
 * Only VEX-encoded forms are used (avoids SSE/AVX transition penalties).
 * No function is called, no callee-saved register is touched, no frame.
 */

        .text
        .globl  scal
        .type   scal, @function
        .align  16
scal:
        /* ---- setup -------------------------------------------------- */
        vbroadcastsd    %xmm0, %ymm1            /* ymm1 = (a,a,a,a)      */
        movq            %rdi, %rcx
        movq            %rdi, %r8
        shrq            $2, %rcx                /* rcx = floor(n/4)      */
        andq            $3, %r8                 /* r8  = n mod 4         */

        /* ---- main vector loop: 4 doubles per iteration --------------- */
        testq           %rcx, %rcx
        je              .Ltail
        .align  16
.Lvec_loop:
        vmovupd         (%rsi), %ymm2           /* load  x[i..i+3]       */
        vmulpd          %ymm1, %ymm2, %ymm2     /* * a                   */
        vmovupd         %ymm2, (%rsi)           /* store x[i..i+3]       */
        addq            $32, %rsi               /* next 4 elements       */
        decq            %rcx
        jne             .Lvec_loop

        /* ---- tail: exactly n mod 4 elements (0..3) ------------------ */
.Ltail:
        cmpq            $2, %r8
        jl              .Ltail1                 /* 0 or 1 element left   */

        /* two elements */
        vmovupd         (%rsi), %xmm3           /* load  x[i], x[i+1]    */
        vmulpd          %xmm1, %xmm3, %xmm3     /* %xmm1 = (a,a)         */
        vmovupd         %xmm3, (%rsi)           /* store                 */
        addq            $16, %rsi
        subq            $2, %r8                 /* 2 -> 0, 3 -> 1        */

.Ltail1:
        testq           %r8, %r8
        je              .Ldone

        /* one element */
        vmovsd          (%rsi), %xmm4
        vmulsd          %xmm0, %xmm4, %xmm4     /* scalar a * x[n-1]     */
        vmovsd          %xmm4, (%rsi)

.Ldone:
        vzeroupper                              /* be nice to SSE caller */
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
