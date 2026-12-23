/*
 * prefix_sum.S — GNU assembler (AT&T syntax), x86-64 Linux, System V ABI
 *
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = a[0] + a[1] + ... + a[i]        (inclusive prefix sum)
 *
 * Register usage at entry:
 *   rdi = n  (>= 1)
 *   rsi = a
 *   rdx = out  (does not overlap a)
 *
 * Strategy
 * --------
 * The scalar sum has a true serial dependency, so the main loop processes
 * 4 elements (2 x SSE2 128-bit) per iteration:
 *   1. an intra-block inclusive scan is computed with vector shifts/adds,
 *   2. the running scalar "carry" (prefix total of everything before the
 *      block) is broadcast and added to every lane, then the block is
 *      stored,
 *   3. the carry register advances once per 4 elements.
 * A scalar loop handles the remaining 0..3 tail elements.
 *
 * Only SSE2 (baseline for x86-64) is used; no function calls, no
 * callee-saved registers are touched.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* rcx = number of full 4-element blocks */
        mov     rcx, rdi
        shr     rcx, 2
        xor     eax, eax                /* running total (carry) = 0 */
        jz      .Ltail

.Lblock_loop:
        /*
         * rax = carry  : prefix sum of all elements before this block
         * xmm0         : a[i+0], a[i+1]
         * xmm1         : a[i+2], a[i+3]
         */
        movdqu  xmm0, [rsi]
        movdqu  xmm1, [rsi+16]

        /* inclusive scan inside each 2-element group:
         * x + (x << 64) = (x0, x0 + x1) */
        movdqa  xmm2, xmm0
        psllq   xmm2, 64
        paddq   xmm0, xmm2              /* (a0, a0+a1) */
        movdqa  xmm2, xmm1
        psllq   xmm2, 64
        paddq   xmm1, xmm2              /* (a2, a2+a3) */

        /* fold the first group's total into the second group */
        movdqa  xmm3, xmm0
        psrlq   xmm3, 64
        movq    r8, xmm3                /* S01 = a0 + a1 */
        movq    xmm3, r8
        pshufd  xmm3, xmm3, 0x44        /* broadcast S01 into both qwords */
        paddq   xmm1, xmm3              /* (S01+a2, S01+a2+a3) */

        /* advance the running total by this block's total (before the
         * carry is folded in, xmm1's high qword is the block total) */
        movdqa  xmm4, xmm1
        psrlq   xmm4, 64
        movq    r8, xmm4                /* S0123 = a0+a1+a2+a3 */
        add     rax, r8

        /* fold the incoming carry into every lane and store */
        movq    xmm4, rax
        pshufd  xmm4, xmm4, 0x44        /* broadcast carry */
        paddq   xmm0, xmm4
        paddq   xmm1, xmm4

        movdqu  [rdx], xmm0
        movdqu  [rdx+16], xmm1

        add     rsi, 32
        add     rdx, 32
        dec     rcx
        jnz     .Lblock_loop

.Ltail:
        /* handle the remaining n & 3 elements (0..3) scalar */
        mov     rcx, rdi
        and     rcx, 3
        jz      .Ldone

        /* here rax = prefix sum of all previously processed elements,
         * rsi/rdx already point at the first tail element */
.Ltail_loop:
        add     rax, [rsi]
        mov     [rdx], rax
        add     rsi, 8
        add     rdx, 8
        dec     rcx
        jnz     .Ltail_loop

.Ldone:
        ret

        .size   prefix_sum, . - prefix_sum
        .section .note.GNU-stack,"",@progbits
