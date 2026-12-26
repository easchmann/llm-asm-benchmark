/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *
 *   s = 0
 *   for i in 0..n-1: s += a[i]; out[i] = s
 *
 * System V AMD64: n -> %rdi, a -> %rsi, out -> %rdx
 *
 * AVX2 path: 4 longs per iteration using the classic log-step
 * in-register prefix sum (shift by 1 element, shift by 2 elements),
 * then add the broadcast running total carried in %ymm1.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .align  16
prefix_sum:
        xor     %eax, %eax              /* s = 0            */
        xor     %ecx, %ecx              /* i = 0            */
        test    %rdi, %rdi
        jle     .Ldone                  /* defensive: n <= 0 */

        cmp     $4, %rdi
        jl      .Ltail                  /* too short to vectorize */

        vpxor   %xmm1, %xmm1, %xmm1     /* running sum broadcast = 0 */
        vmovdqa .LCmask1(%rip), %ymm4   /* [ 0, -1, -1, -1 ]  */
        vmovdqa .LCmask2(%rip), %ymm5   /* [ 0,  0, -1, -1 ]  */

        mov     %rdi, %r8
        and     $-4, %r8                /* vectorized element count */

        .align  16
.Lvloop:
        vmovdqu (%rsi,%rcx,8), %ymm0            /* v = a[i..i+3]           */

        vpermq  $0x90, %ymm0, %ymm2             /* [v0,v0,v1,v2]           */
        vpand   %ymm4, %ymm2, %ymm2            /* [ 0,v0,v1,v2]           */
        vpaddq  %ymm2, %ymm0, %ymm0            /* pairwise sums           */

        vpermq  $0x40, %ymm0, %ymm2             /* [w0,w0,w0,w1]           */
        vpand   %ymm5, %ymm2, %ymm2            /* [ 0, 0,w0,w1]           */
        vpaddq  %ymm2, %ymm0, %ymm0            /* lane-local prefix sums  */

        vpaddq  %ymm1, %ymm0, %ymm0            /* add carried running sum */
        vmovdqu %ymm0, (%rdx,%rcx,8)           /* store out[i..i+3]       */

        vpermq  $0xff, %ymm0, %ymm1            /* broadcast new total     */

        add     $4, %rcx
        cmp     %r8, %rcx
        jb      .Lvloop

        vmovq   %xmm1, %rax             /* scalar running sum for the tail */
        vzeroupper

        .align  16
.Ltail:
        cmp     %rdi, %rcx
        jae     .Ldone
        add     (%rsi,%rcx,8), %rax
        mov     %rax, (%rdx,%rcx,8)
        inc     %rcx
        jmp     .Ltail

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .align  32
.LCmask1:
        .quad   0, -1, -1, -1
        .align  32
.LCmask2:
        .quad   0, 0, -1, -1

        .section .note.GNU-stack,"",@progbits
