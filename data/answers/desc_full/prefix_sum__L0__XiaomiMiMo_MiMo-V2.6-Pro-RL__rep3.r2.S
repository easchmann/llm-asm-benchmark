/* prefix_sum(n, a, out) - inclusive prefix sum of 64-bit signed values.
 *
 * ABI:   rdi = n, rsi = const long *a, rdx = long *out   (System V x86-64)
 *
 * Algorithm:
 *   The AVX2 body processes 4 elements at a time.  For a block
 *   x = [x0 x1 x2 x3] the in-block inclusive prefix is built from
 *   shift-down-1 and shift-down-2 helpers:
 *
 *        y = x + shift_down_1(x) = [x0, x0+x1, x1+x2, x2+x3]
 *        p = y + shift_down_2(y) = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *
 *   where shift_down_k moves every qword k slots up (zeros in the low
 *   slots).  The shuffling is done with vpermq plus a constant AND mask.
 *
 *   The running total is broadcast in all four lanes of ymm7:
 *        out_block = p + total
 *        total     = total + p3        (p3 = sum over the block)
 *   so the loop-carried dependency is a single add per 4 elements.
 *
 *   Whatever is left (0..3 elements) is finished with a scalar tail.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* rdi = n, rsi = a, rdx = out ; n >= 1 */
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %r8               /* r8 = n                            */
        shr     $2, %r8                 /* number of full 4-element blocks   */
        xor     %ecx, %ecx              /* i = 0                             */
        vpxor   %ymm7, %ymm7, %ymm7     /* running total broadcast in ymm7   */

        test    %r8, %r8
        je      .Ltail_setup

        vmovdqu .Lmask1(%rip), %ymm9    /* [ 0, -1, -1, -1 ]                 */
        vmovdqu .Lmask2(%rip), %ymm10   /* [ 0,  0, -1, -1 ]                 */

        .p2align 4
.Lloop:
        vmovdqu (%rsi,%rcx,8), %ymm0            /* x  = [x0 x1 x2 x3]       */
        vpermq  $0x90, %ymm0, %ymm1             /* [x0 x0 x1 x2]            */
        vpand   %ymm9, %ymm1, %ymm1             /* [ 0 x0 x1 x2]            */
        vpaddq  %ymm0, %ymm1, %ymm2             /* y = x + shift_down_1(x)  */
        vpermq  $0x40, %ymm2, %ymm3             /* [y0 y0 y0 y1]            */
        vpand   %ymm10, %ymm3, %ymm3            /* [ 0  0 y0 y1]            */
        vpaddq  %ymm2, %ymm3, %ymm6             /* p = y + shift_down_2(y)  */
        vpaddq  %ymm6, %ymm7, %ymm4             /* out = p + total          */
        vpermq  $0xFF, %ymm6, %ymm5             /* broadcast block sum      */
        vpaddq  %ymm5, %ymm7, %ymm7             /* total += block sum       */
        vmovdqu %ymm4, (%rdx,%rcx,8)

        add     $4, %rcx
        dec     %r8
        jnz     .Lloop

.Ltail_setup:
        cmp     %rdi, %rcx
        jge     .Ldone
        vmovq   %xmm7, %rax             /* rax = running total s             */

        .p2align 4
.Ltail:
        add     (%rsi,%rcx,8), %rax
        mov     %rax, (%rdx,%rcx,8)
        add     $1, %rcx
        cmp     %rdi, %rcx
        jl      .Ltail

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .p2align 5
.Lmask1:
        .quad   0x0000000000000000, 0xffffffffffffffff
        .quad   0xffffffffffffffff, 0xffffffffffffffff
.Lmask2:
        .quad   0x0000000000000000, 0x0000000000000000
        .quad   0xffffffffffffffff, 0xffffffffffffffff

        .section .note.GNU-stack,"",@progbits
