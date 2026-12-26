/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * out[i] = a[0] + a[1] + ... + a[i]   (64-bit signed addition)
 *
 * System V AMD64: n = %rdi, a = %rsi, out = %rdx.
 * Only caller-saved registers are used -> no prologue/epilogue,
 * no stack frame, no callee-saved register is touched.
 *
 * Vector part: 4 elements per iteration (AVX2, 4 x int64).
 *   Within a 4-element chunk the inclusive scan is built
 *   logarithmically; the carried total s of all previous elements
 *   lives in %ymm7 (all four lanes equal to s).
 * Scalar tail: the remaining n % 4 elements, with s in %rax.
 * Every load/store stays strictly inside the two arrays.
 *
 * (The previous version used vpblendq to mask the carry; that
 *  instruction did not assemble, so the carry masking is now done
 *  with a per-lane byte shift followed by a vpermq lane pick.
 *  Both are AVX2 instructions with at most three operands.)
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n / 4  = nvec              */
        movq    %rdi, %r8
        andq    $3, %r8                 /* r8  = n % 4  = tail elements     */

        xorl    %eax, %eax              /* s = 0 (used when nvec == 0)      */

        testq   %rcx, %rcx
        je      .Ltail

        vpxor   %ymm7, %ymm7, %ymm7     /* s_vec = [0,0,0,0]                */

        .p2align 4
.Lvec:
        /* v = [a0, a1, a2, a3]                                             */
        vmovdqu (%rsi), %ymm0

        /* level 1: pair sums.  A VEX.256 byte shift works inside each
           128-bit lane -> [0, a0, 0, a2], adding it to v gives
           pv = [a0, c1, a2, c2] with c1 = a0+a1, c2 = a2+a3.               */
        vpslldq $8, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm2

        /* level 2: broadcast c1 = pv[1] to every lane ...                   */
        vpermq  $0x55, %ymm2, %ymm6     /* e = [c1, c1, c1, c1]             */

        /* ... and keep it only in lanes 2 and 3:
             [c1,c1,c1,c1] --psrldq 8--> [c1,0,c1,0]
             --vpermq 0x8D--> [0,0,c1,c1]   (lane i <- src[imm>>2i & 3])    */
        vpsrldq $8, %ymm6, %ymm3
        vpermq  $0x8D, %ymm3, %ymm3     /* carry = [0, 0, c1, c1]           */

        /* local = [a0, c1, a0+a1+a2, a0+a1+a2+a3]  (in-chunk incl. scan)   */
        vpaddq  %ymm3, %ymm2, %ymm4

        /* result = local + s  -->  out[k .. k+3]                           */
        vpaddq  %ymm7, %ymm4, %ymm5
        vmovdqu %ymm5, (%rdx)

        /* new running total = result[3] = s + (sum of the 4 new elements);
           broadcast it to all four lanes for the next iteration.           */
        vpermq  $0xFF, %ymm5, %ymm7     /* s_vec = [s,s,s,s]                */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

        vmovq   %xmm7, %rax             /* s = s_vec[0]                     */

.Ltail:
        testq   %r8, %r8
        je      .Ldone
.Ltail_loop:
        addq    (%rsi), %rax            /* s     += a[i]                    */
        movq    %rax, (%rdx)            /* out[i] = s                       */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
