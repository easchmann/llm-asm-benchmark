    .text
    .globl prefix_sum
    .type prefix_sum, @function

/*
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n
 *   rsi = a
 *   rdx = out
 *
 * out[i] = sum_{j<=i} a[j]
 *
 * Strategy: vectorized with AVX2 using 4-wide lanes.
 *   For each block of 4 elements v = [a0,a1,a2,a3]:
 *     t = v + shift_by_1_lane(v)        -> [a0, a0+a1, a1+a2, a2+a3]
 *     p = t + shift_by_2_lanes(t)       -> [a0, a0+a1, a0+a1+a2, a0+..+a3]
 *   then add broadcast running carry, and update carry from lane 3.
 * Lane shifts across the 128-bit halves require vperm2i128 / vpalignr-like
 * sequences; we use vpermq with zero-blending which is simple and correct.
 */

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax              /* i = 0 */

    /* Check for AVX2 availability is not required: problem statement
       permits AVX2 unconditionally. */

    cmpq    $4, %rdi
    jb      .Lscalar_init

    vpxor   %xmm3, %xmm3, %xmm3     /* carry = 0 (ymm3 low lane used) */
    vpxor   %xmm5, %xmm5, %xmm5     /* zero register */

    movq    %rdi, %rcx
    andq    $-4, %rcx               /* number of elements in vector part */

.Lvec_loop:
    vmovdqu (%rsi,%rax,8), %ymm0    /* v = [a0,a1,a2,a3] */

    /* shift lanes up by 1: [0, a0, a1, a2] */
    vpermq  $0x90, %ymm0, %ymm1     /* [a0,a0,a1,a2] (sel 0,0,1,2) */
    vpblendd $0x03, %ymm5, %ymm1, %ymm1   /* zero lowest qword -> [0,a0,a1,a2] */
    vpaddq  %ymm1, %ymm0, %ymm0     /* [a0, a0+a1, a1+a2, a2+a3] */

    /* shift lanes up by 2: [0, 0, t0, t1] */
    vpermq  $0x40, %ymm0, %ymm1     /* (sel 0,0,0,1) -> [t0,t0,t0,t1] */
    vpblendd $0x0F, %ymm5, %ymm1, %ymm1   /* zero two lowest qwords */
    vpaddq  %ymm1, %ymm0, %ymm0     /* full 4-element prefix sum */

    /* add running carry (broadcast) */
    vpbroadcastq %xmm3, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rax,8)

    /* new carry = lane 3 */
    vextracti128 $1, %ymm0, %xmm3
    vpunpckhqdq %xmm3, %xmm3, %xmm3 /* move high qword to low */

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

    vmovq   %xmm3, %r8              /* running sum in r8 */
    vzeroupper

    cmpq    %rdi, %rax
    jae     .Ldone
    jmp     .Lscalar_loop

.Lscalar_init:
    xorl    %r8d, %r8d

.Lscalar_loop:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
