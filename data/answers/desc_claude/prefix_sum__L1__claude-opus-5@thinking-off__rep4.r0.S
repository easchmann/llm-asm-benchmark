    .text
    .globl prefix_sum
    .type prefix_sum, @function

/* void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 */
prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax              /* running sum s = 0 */
    xorl    %ecx, %ecx              /* i = 0 */

    cmpq    $4, %rdi
    jl      .Lscalar

    movq    %rdi, %r8
    andq    $-4, %r8                /* vector trip count = n & ~3 */

    vpxor   %xmm2, %xmm2, %xmm2     /* permanent zero */
    vpxor   %xmm3, %xmm3, %xmm3     /* broadcast running sum = 0 */

    .p2align 4
.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0        /* [x0 x1 x2 x3] */

    vpermq  $0x90, %ymm0, %ymm1         /* lanes 0,0,1,2 */
    vpblendd $0x03, %ymm2, %ymm1, %ymm1 /* -> [0 x0 x1 x2] */
    vpaddq  %ymm1, %ymm0, %ymm0

    vpermq  $0x40, %ymm0, %ymm1         /* lanes 0,0,0,1 */
    vpblendd $0x0F, %ymm2, %ymm1, %ymm1 /* zero low two qwords */
    vpaddq  %ymm1, %ymm0, %ymm0         /* 4-wide prefix sum */

    vpaddq  %ymm3, %ymm0, %ymm0         /* add carried running sum */
    vmovdqu %ymm0, (%rdx,%rcx,8)

    vpermq  $0xFF, %ymm0, %ymm3         /* broadcast new running sum */

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec

    vmovq   %xmm3, %rax
    vzeroupper

.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
    .p2align 4
.Ltail:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
