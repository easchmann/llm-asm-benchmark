    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

    .p2align 4
prefix_sum:
    /* System V AMD64: rdi = n, rsi = a, rdx = out */
    movq    %rdi, %rcx              /* rcx = elements left to process        */
    xorl    %r8d, %r8d              /* scalar running sum, used by the tail  */

    cmpq    $4, %rcx
    jl      .Ltail_start            /* n < 4: nothing to vectorise           */

    vpxor   %ymm10, %ymm10, %ymm10  /* ymm10 = 0 (source for the zero-fill)  */
    vpxor   %ymm11, %ymm11, %ymm11  /* ymm11 = broadcast of running prefix   */

    .p2align 4
.Lvloop:
    vmovdqu   (%rsi), %ymm0               /* v = a[i..i+3]                   */

    /* --- inclusive scan of the four 64-bit lanes of v ---                 */
    vpermq    $0x93, %ymm0, %ymm1         /* rotate lanes left: [a3,a0,a1,a2]*/
    vpblendd  $0x03, %ymm10, %ymm1, %ymm1 /* clear lane 0 -> [0,a0,a1,a2]    */
    vpaddq    %ymm1, %ymm0, %ymm0         /* [a0,a0+a1,a1+a2,a2+a3]          */
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1 /* shift left 2 lanes, zero filled */
    vpaddq    %ymm1, %ymm0, %ymm0         /* full in-vector prefix sums      */

    /* --- add the prefix of all previous blocks, store, update carry ---   */
    vpaddq    %ymm11, %ymm0, %ymm0        /* + running prefix                */
    vmovdqu   %ymm0, (%rdx)               /* out[i..i+3] = v                 */
    vpermq    $0xFF, %ymm0, %ymm11        /* carry = lane 3 = block total    */

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvloop

    vmovq   %xmm11, %r8             /* scalar running sum for the tail        */

.Ltail_start:
    testq   %rcx, %rcx
    jle     .Lret

    .p2align 4
.Ltail:
    addq    (%rsi), %r8             /* r8 += a[i]                            */
    movq    %r8, (%rdx)             /* out[i] = r8                           */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jg      .Ltail

.Lret:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
