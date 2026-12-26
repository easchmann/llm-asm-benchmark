/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * out[i] = sum( a[0 .. i] )   (64-bit signed, wrapping add)
 *
 * System V AMD64 ABI: n=%rdi, a=%rsi, out=%rdx.
 * Only caller-saved registers are used -> no prologue/epilogue, no stack.
 *
 * Strategy: scan 4 elements at a time with AVX2 (logarithmic
 * intra-chunk inclusive scan plus a carried running total kept in a
 * vector register), then finish the remaining n%4 elements with a
 * scalar loop.  Both SIMD pointers and the tail pointers advance
 * strictly inside the arrays, so nothing is read/stored out of bounds.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n / 4  -- vector chunks    */
        andl    $3, %edi                /* edi = n % 4  (zero-extends)      */
        movl    %edi, %r8d              /* r8  = n % 4  -- tail elements    */

        xorl    %eax, %eax              /* s = 0 (used only if nvec == 0)   */

        testq   %rcx, %rcx
        je      .Ltail

        vpxor   %ymm7, %ymm7, %ymm7     /* s_vec = [0,0,0,0]                */
        vpxor   %ymm8, %ymm8, %ymm8     /* zero vector, used by vpblendq    */

        .p2align 4
.Lvec:
        /* v = [a0, a1, a2, a3]                                             */
        vmovdqu (%rsi), %ymm0

        /* byte shift by one *element* (8); VEX.256 shifts inside each
           128-bit lane:  [0, a0, 0, a2]                                    */
        vpslldq $8, %ymm0, %ymm1

        /* pv = [a0, c1, a2, c2],  c1 = a0+a1,  c2 = a2+a3                  */
        vpaddq  %ymm1, %ymm0, %ymm2

        /* b = [c1, c1, c1, c1]                                            */
        vpermq  $0x55, %ymm2, %ymm6

        /* carry = [0, 0, c1, c1]  (zero on lanes 0,1 / b on lanes 2,3)      */
        vpblendq $0x0C, %ymm6, %ymm8, %ymm3

        /* local = [a0, c1, a0+a1+a2, a0+a1+a2+a3]  (inclusive scan)         */
        vpaddq  %ymm3, %ymm2, %ymm4

        /* result = local + s_vec  --> out[k..k+3]                          */
        vpaddq  %ymm7, %ymm4, %ymm5
        vmovdqu %ymm5, (%rdx)

        /* carry the chunk total T = local[3] into the running total         */
        vpermq  $0xFF, %ymm4, %ymm6     /* [T, T, T, T]                     */
        vpaddq  %ymm6, %ymm7, %ymm7     /* s_vec += T                       */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

        vmovq   %xmm7, %rax             /* s = s_vec[0]                     */

.Ltail:
        testq   %r8, %r8
        je      .Ldone
.Ltail_loop:
        addq    (%rsi), %rax            /* s   += a[i]                      */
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
