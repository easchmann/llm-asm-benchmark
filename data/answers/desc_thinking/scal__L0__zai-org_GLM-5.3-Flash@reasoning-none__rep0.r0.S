/*
 * void scal(long n, double a, double *x);
 *
 * for (long i = 0; i < n; i++) x[i] = a * x[i];
 * x is updated in place.
 *
 * System V AMD64 arguments:  n -> %rdi,  a -> %xmm0 (low 64 bits),  x -> %rsi.
 *
 * Strategy:
 *   - broadcast 'a' into all four double lanes of %ymm0,
 *   - main loop multiplies 4 doubles per iteration with 256-bit AVX,
 *   - the last n%4 (0..3) elements are handled with scalar multiplies,
 *     so every memory access stays inside the array, and no do-not-
 *     -touch page past the end is ever read.
 *   - all loads/stores are unaligned-safe (VEX-encoded ops impose no
 *     data alignment requirement).
 */

        .text
        .p2align 4

        .globl  scal
        .type   scal, @function
scal:
        /* ---- %ymm0 = { a, a, a, a } ---------------------------------
           (AVX2 equivalent: vbroadcastsd %xmm0, %ymm0)                 */
        vshufpd         $0, %xmm0, %xmm0, %xmm0     /* %xmm0 = { a, a }  */
        vinsertf128     $1, %xmm0, %ymm0, %ymm0     /* %ymm0 = {a,a,a,a} */

        /* ---- split n into 4-wide blocks plus a 0..3 element tail ---- */
        movq            %rdi, %rax                  /* %rax = n          */
        andq            $3, %rdi                    /* %rdi = n % 4      */
        shrq            $2, %rax                    /* %rax = n / 4      */

        /* ---- vector part: n/4 blocks of 4 doubles ------------------- */
        testq           %rax, %rax
        je              .Ltail
.Lvec_loop:
        vmulpd          (%rsi), %ymm0, %ymm1        /* %ymm1 = a * x[i..i+3] */
        vmovupd         %ymm1, (%rsi)               /* store back in place   */
        addq            $32, %rsi                   /* advance 4 doubles     */
        decq            %rax
        jne             .Lvec_loop

        /* ---- scalar tail: the remaining 0..3 elements --------------- */
.Ltail:
        testq           %rdi, %rdi
        je              .Ldone
.Lscal_loop:
        vmulsd          (%rsi), %xmm0, %xmm1        /* %xmm1 = a * x[i]  */
        vmovsd          %xmm1, (%rsi)               /* store back in place */
        addq            $8, %rsi                    /* advance 1 double   */
        decq            %rdi
        jne             .Lscal_loop

.Ldone:
        vzeroupper                                  /* clear upper YMM state */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
