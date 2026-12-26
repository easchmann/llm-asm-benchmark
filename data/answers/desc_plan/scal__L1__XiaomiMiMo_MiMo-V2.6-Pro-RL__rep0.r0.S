/*
 *  scal(long n, double a, double *x)
 *
 *  System V AMD64 ABI:  n in %rdi, a in %xmm0, x in %rsi.
 *
 *  Computes x[i] = a * x[i] for i = 0 .. n-1 (in place, n >= 1).
 *
 *  Strategy:
 *    phase 1 : 4 doubles / iteration with 256-bit AVX2 vmulpd  (n >> 2 trips)
 *    phase 2 : 2 doubles with 128-bit VEX vmulpd               (at most 1 trip)
 *    phase 3 : 1 double with VEX vmulsd                        (at most 1 trip)
 *  4*(n/4) + 2*((n&3)/2) + ((n&3)&1) = n elements, so exactly n doubles are
 *  touched and no access ever runs past x[n-1] (x is only assumed to hold n
 *  doubles, no alignment requirement, unaligned loads/stores everywhere).
 *
 *  Only caller-saved registers are used: nothing is pushed/popped and no
 *  stack frame is built, so no CFI bookkeeping is required.
 */

        .text
        .align  16
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              /* n <= 0: contract says n >= 1,   */
        jle     .Ldone                  /* but bail out cleanly anyway     */

        /* x[i] is multiplied by the four-fold broadcast of a.
           %ymm1 = (a,a,a,a), therefore %xmm1 = (a,a) for the 128-bit tail.
           %xmm0 keeps the original scalar a for the last element.        */
        vbroadcastsd %xmm0, %ymm1

        movq    %rdi, %rdx
        andq    $3, %rdx                /* %rdx = remaining = n & 3        */
        shrq    $2, %rdi                /* %rdi = trip count  = n >> 2     */

        testq   %rdi, %rdi
        jz      .Lvec_done

        .align  16
.Lvec_loop:                             /* 4 doubles = 32 bytes per trip   */
        vmulpd  (%rsi), %ymm1, %ymm3    /* load 32B (no alignment needed) */
        vmovupd %ymm3, (%rsi)           /* store 32B                      */
        addq    $32, %rsi
        decq    %rdi
        jnz     .Lvec_loop

.Lvec_done:
        cmpq    $2, %rdx                /* at least 2 elements left?       */
        jl      .Lone_left              /* no -> maybe one scalar element  */
        vmulpd  (%rsi), %xmm1, %xmm3    /* (a,a) * [x[k], x[k+1]]          */
        vmovupd %xmm3, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdx

.Lone_left:
        testq   %rdx, %rdx              /* odd remainder -> one last elem  */
        jz      .Ldone
        vmulsd  (%rsi), %xmm0, %xmm3    /* a * x[n-1]                      */
        vmovsd  %xmm3, (%rsi)

.Ldone:
        vzeroupper                      /* clean upper YMM state for caller */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
