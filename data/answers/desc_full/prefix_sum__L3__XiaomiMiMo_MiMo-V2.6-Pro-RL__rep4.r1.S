/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   out[i] = a[0] + a[1] + ... + a[i],      0 <= i < n
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 *
 * Implemented with baseline SSE2 only (no VEX / AVX / AVX2 / AVX-512), so it
 * is legal to execute on any x86-64 CPU.
 *
 * Strategy: 4 elements per iteration.
 *   b0 = [x0,x1], b1 = [x2,x3]
 *   b0 -> [x0, x0+x1]            (movdqa / pslldq $8 / paddq)
 *   b1 -> [x2, x2+x3]
 *   s1 = x0+x1 duplicated with pshufd $0xEE (high qword duplicated)
 *   b1 += s1_broadcast  ->  [x0+x1+x2, x0+x1+x2+x3]
 *   both += carry_broadcast
 *   store, and pshufd $0xEE on b1 gives the new broadcast carry.
 *
 * %rdi = n, %rsi = a, %rdx = out, %rcx = elements left,
 * %r8  = scalar running carry, %xmm6 = broadcast of the running carry.
 */
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

        .p2align 4
prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone                     /* n <= 0 : nothing to do           */

        xorq    %r8, %r8                   /* carry = 0                        */
        movq    %rdi, %rcx                 /* rcx = remaining count            */

        cmpq    $4, %rcx
        jb      .Ltail                     /* fewer than 4 elements: scalar    */

        movq    %r8, %xmm6                 /* xmm6 = [carry, carry]            */
        pshufd  $0x44, %xmm6, %xmm6

        .p2align 4
.Lloop4:                                   /* ---- 4 elements per iteration --- */
        movdqu  (%rsi), %xmm0              /* [x0, x1]                         */
        movdqu  16(%rsi), %xmm1            /* [x2, x3]                         */

        movdqa  %xmm0, %xmm2
        pslldq  $8, %xmm2                  /* [0, x0]                          */
        paddq   %xmm2, %xmm0               /* [x0, x0+x1]                      */

        movdqa  %xmm1, %xmm3
        pslldq  $8, %xmm3                  /* [0, x2]                          */
        paddq   %xmm3, %xmm1               /* [x2, x2+x3]                      */

        pshufd  $0xEE, %xmm0, %xmm2        /* [x0+x1, x0+x1]                   */
        paddq   %xmm2, %xmm1               /* [p2, p3]  (full block prefix)    */

        paddq   %xmm6, %xmm0               /* [out0, out1]                     */
        paddq   %xmm6, %xmm1               /* [out2, out3]                     */

        movdqu  %xmm0, (%rdx)
        movdqu  %xmm1, 16(%rdx)

        pshufd  $0xEE, %xmm1, %xmm6        /* xmm6 = [newcarry, newcarry]      */

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4

        movq    %xmm6, %r8                 /* bring the carry back to GPR      */

.Ltail:                                    /* ---- 0..3 leftover elements ---- */
        testq   %rcx, %rcx
        je      .Ldone
.Lscalar:
        addq    (%rsi), %r8
        movq    %r8, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Lscalar

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
