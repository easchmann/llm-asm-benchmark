/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64 calling convention:
 *   rdi = n   (long, n >= 1)
 *   rsi = a   (const long *)
 *   rdx = out (long *)
 *
 * Semantics:
 *   long s = 0;
 *   for (long i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 *
 * Implementation notes
 * --------------------
 * - Only SSE2 is used, so the code runs on every x86-64 CPU and there are
 *   no AVX/SSE transition problems (no vzeroupper needed).
 * - Four qwords are summarised at once.  For v = [a0 a1 a2 a3]:
 *
 *       movdqa v, t1 ; pslldq $8, t1 ; paddq t1, v
 *           v  = [a0,        a0+a1,       a1+a2,       a2+a3]
 *       movdqa v, t2 ; pslldq $8, t2 ; pslldq $8, t2 ; paddq t2, v
 *           v  = [a0,        a0+a1,       a0+a1+a2,    a0+a1+a2+a3]
 *
 *   i.e. in-register prefix sum in six instructions (the second shift pair
 *   zeroes the low two lanes and drops the now useless top lane).
 * - The running total c lives in xmm7 in broadcast form [c,c]; it is added
 *   to the first vector of a block and then propagated to the following
 *   vectors with pshufd $0xEE (duplicates the high qword into both qwords).
 *   xmm7 therefore always holds [s,s] where s is the sum of all elements
 *   written so far.
 * - Main loop: 16 longs (4 vectors) per iteration, then a 4-wide tail loop,
 *   then at most 3 scalar elements.
 * - Reads are only performed when enough elements remain; no 16-byte read
 *   is issued near the end of the arrays.
 * - a and out may be unaligned (movdqu / movdqu).
 * - The 64-bit adds wrap two's-complement, exactly like the C code.
 */

/* ------------------------------------------------------------------ */
/* scan4  \v, \t1, \t2 :  \v <- prefix sums of the 4 qwords in \v      */
/* ------------------------------------------------------------------ */
        .macro  scan4 v, t1, t2
        movdqa  \v, \t1
        pslldq  $8, \t1
        paddq   \t1, \v
        movdqa  \v, \t2
        pslldq  $8, \t2
        pslldq  $8, \t2
        paddq   \t2, \v
        .endm

        .section .note.GNU-stack,"",@progbits

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        cmpq    $1, %rdi                /* nothing to do for n < 1        */
        jl      .Ldone

        pxor    %xmm7, %xmm7            /* carry = broadcast 0 -> [0,0]   */

        cmpq    $16, %rdi
        jb      .Lblock4

        .p2align 4
.L16body:
        movdqu  (%rsi), %xmm0           /* load 16 longs                  */
        movdqu  16(%rsi), %xmm1
        movdqu  32(%rsi), %xmm2
        movdqu  48(%rsi), %xmm3

        scan4   %xmm0, %xmm4, %xmm5     /* local prefix sums              */
        scan4   %xmm1, %xmm4, %xmm5
        scan4   %xmm2, %xmm4, %xmm5
        scan4   %xmm3, %xmm4, %xmm5

        paddq   %xmm7, %xmm0            /* add running total to vector 0  */
        pshufd  $0xEE, %xmm0, %xmm4     /* broadcast its last qword       */
        paddq   %xmm4, %xmm1
        pshufd  $0xEE, %xmm1, %xmm4
        paddq   %xmm4, %xmm2
        pshufd  $0xEE, %xmm2, %xmm4
        paddq   %xmm4, %xmm3
        pshufd  $0xEE, %xmm3, %xmm7     /* new running total = sum so far */

        movdqu  %xmm0, (%rdx)           /* store results                  */
        movdqu  %xmm1, 16(%rdx)
        movdqu  %xmm2, 32(%rdx)
        movdqu  %xmm3, 48(%rdx)

        addq    $16, %rsi
        addq    $16, %rdx
        subq    $16, %rdi
        cmpq    $16, %rdi
        jae     .L16body

        .p2align 4
.Lblock4:
        cmpq    $4, %rdi
        jb      .Lscalar

        .p2align 4
.L4body:
        movdqu  (%rsi), %xmm0
        scan4   %xmm0, %xmm4, %xmm5
        paddq   %xmm7, %xmm0
        pshufd  $0xEE, %xmm0, %xmm7
        movdqu  %xmm0, (%rdx)

        addq    $4, %rsi
        addq    $4, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .L4body

        .p2align 4
.Lscalar:
        testq   %rdi, %rdi              /* remaining 0 .. 3 elements      */
        jle     .Ldone
        movq    %xmm7, %rax             /* scalar running total           */

        .p2align 4
.L1body:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .L1body

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum
