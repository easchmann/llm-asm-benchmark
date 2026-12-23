/* call-id: 397434 */
/* void prefix_sum(long n, const long *a, long *out)
 *   out[i] = sum_{j<=i} a[j]
 * rdi = n, rsi = a, rdx = out
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone

        xorl    %ecx, %ecx              /* index i */
        xorl    %eax, %eax              /* running sum (carry) */

        cmpq    $4, %rdi
        jb      .Lscalar_head

        /* ymm3 = broadcast running carry (starts at 0) */
        vpxor   %xmm3, %xmm3, %xmm3

        movq    %rdi, %r8
        andq    $-4, %r8                /* number of elements handled by vector loop */

        .p2align 4
.Lvec_loop:
        vmovdqu (%rsi,%rcx,8), %ymm0    /* [a0 a1 a2 a3] */

        /* step 1: x += shift_by_1_lanes(x)
         * want [a0, a0+a1, a1+a2, a2+a3]
         * build [0, a0, a1, a2] */
        vpermq  $0x90, %ymm0, %ymm1     /* lanes: (2,1,0,0) -> [a0 a0 a1 a2] */
        vpxor   %xmm2, %xmm2, %xmm2
        vpblendd $0x03, %ymm2, %ymm1, %ymm1  /* zero lowest qword -> [0 a0 a1 a2] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* [a0, a0+a1, a1+a2, a2+a3] */

        /* step 2: x += shift_by_2_lanes(x)
         * build [0, 0, x0, x1] */
        vpermq  $0x40, %ymm0, %ymm1     /* lanes: (1,0,0,0) -> [x0 x0 x0 x1] */
        vpblendd $0x0F, %ymm2, %ymm1, %ymm1  /* zero two low qwords -> [0 0 x0 x1] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* full prefix sum of the 4 elements */

        /* add running carry */
        vpaddq  %ymm3, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx,%rcx,8)

        /* new carry = broadcast of highest element */
        vpermq  $0xFF, %ymm0, %ymm3

        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lvec_loop

        /* extract scalar carry for the tail */
        vmovq   %xmm3, %rax
        vzeroupper

.Lscalar_head:
        cmpq    %rdi, %rcx
        jae     .Ldone

        .p2align 4
.Lscalar_loop:
        addq    (%rsi,%rcx,8), %rax
        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar_loop

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
