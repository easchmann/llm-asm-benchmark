/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *
 *   s = 0
 *   for i in [0, n):  s += a[i];  out[i] = s;
 *
 * System V AMD64: rdi = n, rsi = a, rdx = out
 *
 * Strategy: process 8 elements per iteration with AVX2.
 *   - in-register 4-wide prefix sum of each ymm (shift-add inside the
 *     128-bit lanes, then broadcast the lane-0 total into the high lane)
 *   - add the first vector's total into the second vector
 *   - add the broadcast running carry to both, store, then refresh the
 *     carry from the last element of the second vector
 * The serial dependency per iteration is only vpaddq + vpermq (~4 cycles)
 * for 8 elements.  A scalar loop handles n < 8 and the tail.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              /* i = 0                     */
    xorl    %r8d, %r8d              /* running sum s = 0         */

    cmpq    $8, %rdi
    jl      .Ltail_check            /* too short for the vector loop */

    vpxor   %xmm3, %xmm3, %xmm3     /* zero constant             */
    vpxor   %xmm4, %xmm4, %xmm4     /* carry, broadcast in all 4 qwords */

    movq    %rdi, %rcx
    andq    $-8, %rcx               /* number of elements done vectorized */

    .p2align 4
.Lvloop:
    vmovdqu (%rsi,%rax,8), %ymm0            /* a[i+0 .. i+3] */
    vmovdqu 32(%rsi,%rax,8), %ymm1          /* a[i+4 .. i+7] */

    /* ---- 4-wide prefix sum inside ymm0 ---- */
    vpslldq $8, %ymm0, %ymm2                /* [0,x0, 0,x2]  (per lane)  */
    vpaddq  %ymm2, %ymm0, %ymm0             /* [x0,x0+x1, x2,x2+x3]      */
    vpermq  $0x55, %ymm0, %ymm2             /* broadcast qword 1         */
    vpblendd $0xF0, %ymm2, %ymm3, %ymm2     /* [0,0, t,t]                */
    vpaddq  %ymm2, %ymm0, %ymm0             /* full 4-element prefix     */

    /* ---- 4-wide prefix sum inside ymm1 ---- */
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1
    vpermq  $0x55, %ymm1, %ymm2
    vpblendd $0xF0, %ymm2, %ymm3, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1

    /* ---- propagate total of first vector into second ---- */
    vpermq  $0xFF, %ymm0, %ymm2             /* broadcast ymm0[3]         */
    vpaddq  %ymm2, %ymm1, %ymm1

    /* ---- add running carry, store ---- */
    vpaddq  %ymm4, %ymm0, %ymm0
    vpaddq  %ymm4, %ymm1, %ymm1
    vmovdqu %ymm0, (%rdx,%rax,8)
    vmovdqu %ymm1, 32(%rdx,%rax,8)

    /* ---- new carry = last stored value, broadcast ---- */
    vpermq  $0xFF, %ymm1, %ymm4

    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lvloop

    vmovq   %xmm4, %r8              /* scalar running sum */
    vzeroupper

.Ltail_check:
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Ltail:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
