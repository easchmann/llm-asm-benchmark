/* call-id: 656068 */
/*
 * void scal(long n, double a, double *x)
 *
 *   for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 (Linux):  n -> rdi,  a -> xmm0 (low double),  x -> rsi
 *
 * Strategy:
 *   - broadcast `a` into ymm1 (4 double lanes)
 *   - main loop: two 4-wide vector multiplies per iteration (8 doubles),
 *     with a GUARDED ENTRY: it is skipped entirely when n < 8, so we never
 *     touch x[i..i+7] when such elements do not exist (the previous
 *     do-while form executed one unguarded iteration, writing up to
 *     64 bytes past x for small n -> SIGSEGV)
 *   - one extra 4-wide vector when (n & 4) != 0, and the element index is
 *     advanced by 4 afterwards so the scalar tail starts at the right
 *     element (previous version omitted this, corrupting/de-skipping
 *     elements for n % 8 in 5..7)
 *   - scalar loop for the final 0..3 elements
 *
 * Only VEX (AVX/AVX2) instructions are used, so there is no legacy-SSE
 * state to alias. No callee-saved registers are touched, no calls made.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        vbroadcastsd    %xmm0, %ymm1    /* ymm1 = { a, a, a, a }              */

        movq    %rdi, %r9               /* r9 = n                             */
        andq    $-8, %r9                /* r9 = largest multiple of 8 <= n    */
        xorl    %eax, %eax              /* rax = element index i = 0          */

        cmpq    %r9, %rax               /* i < r9 ?  (r9 == 0 when n < 8)     */
        jae     .Lrem4                  /* n < 8 -> skip main loop entirely   */

.Lloop8:                                /* process x[i..i+7]                  */
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm0
        vmulpd  32(%rsi,%rax,8), %ymm1, %ymm2
        vmovupd %ymm0, (%rsi,%rax,8)
        vmovupd %ymm2, 32(%rsi,%rax,8)
        addq    $8, %rax
        cmpq    %r9, %rax
        jb      .Lloop8

.Lrem4:                                 /* here rax == n & ~7                 */
        testb   $4, %dil                /* (n & 4) != 0 -> one more 4-vector  */
        je      .Ltail
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm0     /* multiply x[i..i+3]         */
        vmovupd %ymm0, (%rsi,%rax,8)
        addq    $4, %rax                        /* i += 4 !!                  */

.Ltail:                                 /* here rax == n - (n & 3)            */
        andl    $3, %edi                /* rdi = leftover element count 0..3  */
        jz      .Ldone
        leaq    (%rsi,%rax,8), %rsi     /* rsi = &x[n - (n & 3)]              */

.Ltail_loop:
        vmulsd  (%rsi), %xmm1, %xmm0    /* xmm0 = a * x[i]                    */
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        subl    $1, %edi
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
