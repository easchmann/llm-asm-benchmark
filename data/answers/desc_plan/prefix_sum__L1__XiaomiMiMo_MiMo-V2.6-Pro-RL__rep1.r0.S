/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64: rdi = n, rsi = a, rdx = out.
 * Leaf function: no stack frame, no callee-saved register, no other call.
 *
 * Elements 0 .. 4*blocks-1 (blocks = n >> 2) are produced by an AVX2
 * inclusive scan over 4-wide blocks, with a broadcast "carry" register
 * holding the total of everything processed so far.  The remaining
 * n & 3 elements are then computed by a scalar tail that continues from
 * that carry.
 *
 * Minor deviation from the plan: the "shift up one lane, insert zero"
 * step of the scan kernel is done with VPERMQ plus an AND against a
 * constant mask loaded once before the loop (instead of VPBLENDD); AND
 * is commutative, so no operand-order ambiguity exists.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* rdi = n, rsi = a, rdx = out */

        movq    %rdi, %r8
        movq    %rdi, %r9
        shrq    $2, %r8                 /* r8 = blocks = n >> 2       */
        andq    $3, %r9                 /* r9 = rem   = n & 3         */

        xorl    %eax, %eax              /* rax = s = 0                */

        testq   %r8, %r8
        je      .Ltail_init             /* n < 4: only the scalar tail */

        /* ---- vector setup, executed once ---- */
        vpxor   %ymm4, %ymm4, %ymm4     /* ymm4 = carry = [0 0 0 0]   */
        vmovdqu .Lmask(%rip), %ymm6     /* ymm6 = [0, ~0, ~0, ~0]     */
        movq    %r8, %rcx               /* rcx = blocks               */

        .p2align 4
.Lblock:
        /* ymm0 = v = [x0 x1 x2 x3] */
        vmovdqu (%rsi), %ymm0
        addq    $32, %rsi

        /* Kernel of section 3 of the plan: inclusive scan of 4 int64. */
        vpermq  $0x93, %ymm0, %ymm1             /* [x3  x0  x1  x2]     */
        vpand   %ymm6, %ymm1, %ymm1             /* [ 0  x0  x1  x2]     */
        vpaddq  %ymm1, %ymm0, %ymm2             /* [x0, x0+x1, x1+x2, x2+x3] */
        vperm2i128 $0x08, %ymm2, %ymm2, %ymm3   /* [ 0   0  x0  x0+x1]  */
        vpaddq  %ymm3, %ymm2, %ymm2             /* local inclusive scan  */
        vpaddq  %ymm4, %ymm2, %ymm2             /* + global carry        */
        vmovdqu %ymm2, (%rdx)                   /* out[i..i+3] written   */
        addq    $32, %rdx
        vpermq  $0xFF, %ymm2, %ymm4             /* carry = broadcast(total) */

        decq    %rcx
        jnz     .Lblock

        /* Move the carried global total into rax for the scalar tail. */
        vmovq   %xmm4, %rax

.Ltail_init:
        movq    %r9, %rcx               /* rcx = rem                  */
        testq   %rcx, %rcx
        je      .Ldone

.Ltail:
        addq    (%rsi), %rax            /* s += a[i]                  */
        movq    %rax, (%rdx)            /* out[i] = s                 */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .align 32
.Lmask:
        .quad   0x0000000000000000
        .quad   0xFFFFFFFFFFFFFFFF
        .quad   0xFFFFFFFFFFFFFFFF
        .quad   0xFFFFFFFFFFFFFFFF

        .section .note.GNU-stack,"",@progbits
