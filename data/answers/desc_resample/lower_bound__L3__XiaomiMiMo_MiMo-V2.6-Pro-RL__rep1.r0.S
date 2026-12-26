        .text

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * SysV AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every key k, idx[i] = min{ j | sorted[j] >= k }, or n if no such j.
 *
 * The keys are processed 4 at a time with a vectorized (AVX2) binary search;
 * the remaining 0..3 keys are finished with a scalar, branch-free binary search.
 * All comparisons are signed 64 bit, so sorted/keys may contain negative values.
 */

        .p2align        4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbp
        movq    %rsp, %rbp
        andq    $-32, %rsp
        subq    $64, %rsp               /* (%rsp) mids, 32(%rsp) values */

        cmpq    $4, %rdx
        jb      .Ltail

        movl    $1, %r9d
        vpbroadcastq %r9, %ymm8         /* constant 1 in every lane */

        .p2align        4
.Lbatch:
        vmovdqu (%rcx), %ymm0           /* 4 keys */
        vpxor   %ymm1, %ymm1, %ymm1     /* lo = 0 */
        vpbroadcastq %rdi, %ymm2        /* hi = n */

        .p2align        4
.Lsloop:
        vpcmpgtq %ymm1, %ymm2, %ymm3    /* active = (hi > lo) */
        vptest  %ymm3, %ymm3
        jz      .Lsdone                 /* all lanes converged */

        vpsubq  %ymm1, %ymm2, %ymm4     /* hi - lo */
        vpsrlq  $1, %ymm4, %ymm4
        vpaddq  %ymm1, %ymm4, %ymm4     /* mid = lo + (hi-lo)/2 */
        vpand   %ymm3, %ymm4, %ymm4     /* inactive lanes -> index 0 (in range) */

        vmovdqu %ymm4, (%rsp)
        movq    0(%rsp), %r9
        movq    8(%rsp), %r10
        movq    16(%rsp), %r11
        movq    24(%rsp), %rax
        movq    (%rsi,%r9,8), %r9
        movq    (%rsi,%r10,8), %r10
        movq    (%rsi,%r11,8), %r11
        movq    (%rsi,%rax,8), %rax
        movq    %r9,  32(%rsp)
        movq    %r10, 40(%rsp)
        movq    %r11, 48(%rsp)
        movq    %rax, 56(%rsp)
        vmovdqu 32(%rsp), %ymm5         /* sorted[mid] */

        vpcmpgtq %ymm5, %ymm0, %ymm6    /* val < key */
        vpand   %ymm3, %ymm6, %ymm6     /* (val <  key) & active  -> move lo */
        vpandn  %ymm3, %ymm6, %ymm7     /* (val >= key) & active  -> move hi */
        vpaddq  %ymm8, %ymm4, %ymm9     /* mid + 1 */

        vpblendvb %ymm6, %ymm9, %ymm1, %ymm1    /* lo = lt ? mid+1 : lo */
        vpblendvb %ymm7, %ymm4, %ymm2, %ymm2    /* hi = ge ? mid   : hi */

        jmp     .Lsloop

.Lsdone:
        vmovdqu %ymm2, (%r8)            /* hi == lower bounds */
        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lbatch

        .p2align        4
.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone

        .p2align        4
.Lkeyloop:
        xorl    %r10d, %r10d            /* lo = 0 */
        movq    %rdi, %r11              /* hi = n */

        .p2align        4
.Lbin:
        cmpq    %r10, %r11              /* while (lo < hi) */
        jbe     .Lbend
        movq    %r11, %rax
        subq    %r10, %rax
        shrq    $1, %rax
        addq    %r10, %rax              /* mid */
        movq    (%rsi,%rax,8), %r9      /* val = sorted[mid] */
        cmpq    (%rcx), %r9             /* val - key */
        leaq    1(%rax), %r9            /* mid + 1 */
        cmovl   %r9, %r10               /* val <  key : lo = mid+1 */
        cmovge  %rax, %r11              /* val >= key : hi = mid   */
        jmp     .Lbin

.Lbend:
        movq    %r11, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Lkeyloop

.Ldone:
        movq    %rbp, %rsp
        popq    %rbp
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
