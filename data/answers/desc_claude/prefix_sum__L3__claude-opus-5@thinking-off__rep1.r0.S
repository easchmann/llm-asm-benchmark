    .text
    .globl prefix_sum
    .type prefix_sum, @function

/*
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * out[i] = sum_{k<=i} a[k]
 *
 * Strategy: process 4 elements at a time with AVX2.
 *   Given v = [a0,a1,a2,a3] (low to high lanes):
 *     t1 = v + (v shifted up by 1 lane)   -> [a0, a0+a1, a1+a2, a2+a3]
 *     t2 = t1 + (t1 shifted up by 2 lanes)-> [a0, a0+a1, a0+..+a2, a0+..+a3]
 *   then add broadcast running carry.
 * Shifting "up by k lanes" (filling with zeros) is done with vperm2i128 /
 * vpalignr style ops; here we use vpermq + masking via vpblendd with zero.
 */

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax              /* index i = 0 */
    xorl    %r8d, %r8d              /* running carry (scalar) */

    cmpq    $4, %rdi
    jb      .Ltail

    movq    %rdi, %rcx
    andq    $-4, %rcx               /* number of elements in vector loop */

    vpxor   %xmm3, %xmm3, %xmm3     /* zero */
    vpxor   %xmm2, %xmm2, %xmm2     /* carry broadcast = 0 */

.Lvec_loop:
    vmovdqu (%rsi,%rax,8), %ymm0    /* [a0,a1,a2,a3] */

    /* shift up by one 64-bit lane, zero fill low lane */
    vpermq  $0x90, %ymm0, %ymm1     /* lanes: [a0,a0,a1,a2]  (idx 0,0,1,2) */
    vpblendd $0x03, %ymm3, %ymm1, %ymm1  /* zero lowest qword -> [0,a0,a1,a2] */
    vpaddq  %ymm1, %ymm0, %ymm0     /* [a0, a0+a1, a1+a2, a2+a3] */

    /* shift up by two 64-bit lanes, zero fill */
    vpermq  $0x40, %ymm0, %ymm1     /* idx 0,0,0,1 -> [b0,b0,b0,b1] */
    vpblendd $0x0f, %ymm3, %ymm1, %ymm1  /* zero two lowest qwords -> [0,0,b0,b1] */
    vpaddq  %ymm1, %ymm0, %ymm0     /* full 4-lane prefix sums */

    vpaddq  %ymm2, %ymm0, %ymm0     /* add running carry */
    vmovdqu %ymm0, (%rdx,%rax,8)

    /* new carry = highest lane, broadcast to all lanes */
    vpermq  $0xff, %ymm0, %ymm2

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

    /* extract scalar carry for the tail */
    vmovq   %xmm2, %r8
    vzeroupper

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Ltail_loop:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
