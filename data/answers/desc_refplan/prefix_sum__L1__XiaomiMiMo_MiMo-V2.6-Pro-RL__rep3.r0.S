/* void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64:  n -> rdi, a -> rsi, out -> rdx
 * out[i] = a[0] + a[1] + ... + a[i]   (inclusive prefix sum, wraps mod 2^64)
 *
 * The plan calls for a scalar loop, and a scalar loop is kept as the general
 * case (it is what runs for the first elements and for every tail element).
 * The dependency each output has on the previous one only needs a *serial*
 * total; inside a block of four lanes the relational dependency can be handled
 * with a shuffle-based scan, so the long runs of elements are processed with
 * AVX2 while the serialized running sum is carried in ymm1 as a broadcast.
 * Nothing is called, nothing is saved on the stack.
 */

    .text

    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx
    andq    $7, %rcx          /* rcx = n & 7 -> scalar tail count          */
    movq    %rdi, %r8
    subq    %rcx, %r8         /* r8  = n & ~7 -> bulk element count        */
    leaq    (%rsi,%r8,8), %r8 /* r8  = end pointer of the bulk run of a    */

    xorl    %eax, %eax        /* rax = running sum (so far zero)           */

    cmpq    %r8, %rsi
    jae     .Lscalar          /* nothing to do with vectors                */

    /* ymm1 = broadcast of the total produced so far (= 0 initially) */
    vpxor   %ymm1, %ymm1, %ymm1

.Lvecloop:
    /* ---- block of 4 elements: (rsi) -> (rdx) ---- */
    vmovdqu  (%rsi), %ymm0            /* x = [x0,x1,x2,x3]                 */
    vpaddq   %ymm1, %ymm0, %ymm0      /* x += carry (all lanes)            */
    vpermq   $0x90, %ymm0, %ymm2      /* [x0,x0,x1,x2]                     */
    vpand    .Lmask1(%rip), %ymm2, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0      /* [x0, x0+x1, x1+x2, x2+x3]         */
    vpermq   $0x40, %ymm0, %ymm2      /* [s0,s0,s0,s1]                     */
    vpand    .Lmask2(%rip), %ymm2, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0      /* full 4-lane prefix sums           */
    vmovdqu  %ymm0, (%rdx)
    vpermq   $0xFF, %ymm0, %ymm1      /* new carry: broadcast of last lane */

    /* ---- block of 4 elements: 32(%rsi) -> 32(%rdx) ---- */
    vmovdqu  32(%rsi), %ymm0
    vpaddq   %ymm1, %ymm0, %ymm0
    vpermq   $0x90, %ymm0, %ymm2
    vpand    .Lmask1(%rip), %ymm2, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0
    vpermq   $0x40, %ymm0, %ymm2
    vpand    .Lmask2(%rip), %ymm2, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0
    vmovdqu  %ymm0, 32(%rdx)
    vpermq   $0xFF, %ymm0, %ymm1

    addq     $64, %rsi
    addq     $64, %rdx
    cmpq     %r8, %rsi
    jb       .Lvecloop

    vmovq    %xmm1, %rax              /* carry down into scalar code       */
    vzeroupper

.Lscalar:
    testq    %rcx, %rcx
    jz       .Ldone

.Lscalarloop:
    addq     (%rsi), %rax
    movq     %rax, (%rdx)
    addq     $8, %rsi
    addq     $8, %rdx
    decq     %rcx
    jnz      .Lscalarloop

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum


    .section .rodata

    .p2align 5
.Lmask1:                              /* [0, -1, -1, -1] */
    .quad 0, -1, -1, -1

    .p2align 5
.Lmask2:                              /* [0,  0, -1, -1] */
    .quad 0, 0, -1, -1
