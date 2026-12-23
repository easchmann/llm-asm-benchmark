/*
 * lower_bound
 *
 *   void lower_bound(long n, const long *sorted, long q,
 *                    const long *keys, long *idx);
 *
 * System V AMD64 argument registers at entry:
 *   rdi = n       number of elements of sorted, at least 1
 *   rsi = sorted  n quadwords, non-decreasing, duplicates allowed
 *   rdx = q       number of keys, at least 1
 *   rcx = keys    q quadwords
 *   r8  = idx     q quadwords, output only
 *
 * For every key, the position of the first element of sorted which is not
 * smaller than the key is stored in idx, or n when there is no such element.
 *
 * Four keys are searched at once, one binary search per 64-bit lane of a YMM
 * register.  A scalar tail of zero to three keys finishes the work.  All
 * comparisons are signed 64-bit, matching the C type of the elements.
 *
 * Every load and store of sorted, keys and idx is unaligned safe.  Only one
 * small binary-search step is used, so no memory outside the legal index
 * range 0 .. n-1 of sorted is ever read.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        .byte   0xf3, 0x0f, 0x1e, 0xfa       /* endbr64 */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbp                    /* n       */
        movq    %rsi, %rbx                    /* sorted  */
        movq    %rcx, %r12                    /* keys    */
        movq    %r8,  %r13                    /* idx     */

        movq    %rdx, %rax
        andq    $3,   %rax                    /* q and 3 : scalar tail */
        movq    %rax, %r8
        shrq    $2,   %rdx
        movq    %rdx, %r14                    /* q shr 2 : vector groups */

        bsrq    %rbp, %rax                    /* n is at least 1 */
        incq    %rax
        movq    %rax, %r15                    /* binary search steps */

        /* ymm7 holds 1 in each 64-bit lane */
        vpcmpeqq %ymm7, %ymm7, %ymm7
        vpsrlq   $63, %ymm7, %ymm7

        testq   %r14, %r14
        jz      .Lscalar

        .p2align 4
.Lvloop:
        vmovdqu     (%r12), %ymm2             /* four keys */
        vpxor       %ymm0, %ymm0, %ymm0       /* lo = 0 in every lane */
        vmovq       %rbp, %xmm1               /* hi = n in every lane */
        vunpcklpd   %xmm1, %xmm1, %xmm1
        vinserti128 $1, %xmm1, %ymm1, %ymm1
        movq        %r15, %r11

        .p2align 4
.Lvinner:
        /* mid = lo + ((hi - lo) shr 1) */
        vpsubq  %ymm0, %ymm1, %ymm6
        vpsrlq  $1, %ymm6, %ymm6
        vpaddq  %ymm0, %ymm6, %ymm6
        /* active lanes only, so that finished lanes never index sorted at n */
        vpcmpgtq %ymm0, %ymm1, %ymm4
        vpand   %ymm4, %ymm6, %ymm6

        /* read the four sorted entries with scalar loads and a small delay */
        vmovq   %xmm6, %rax
        vpextrq $1, %xmm6, %rcx
        vextracti128 $1, %ymm6, %xmm9
        vpextrq $0, %xmm9, %r9
        vpextrq $1, %xmm9, %r10

        movq    (%rbx,%rax,8), %rax
        movq    (%rbx,%rcx,8), %rcx
        movq    (%rbx,%r9,8), %r9
        movq    (%rbx,%r10,8), %r10

        /* assemble the four values in ymm3 */
        vmovq   %rax, %xmm3
        vpinsrq $1, %rcx, %xmm3, %xmm3
        vmovq   %r9, %xmm9
        vpinsrq $1, %r10, %xmm9, %xmm9
        vinserti128 $1, %xmm9, %ymm3, %ymm3

        /* cond = key larger than value in every lane */
        vpcmpgtq %ymm3, %ymm2, %ymm5
        /* lo mask = active and cond, hi mask = active and not cond */
        vpaddq  %ymm7, %ymm6, %ymm8
        vpand   %ymm5, %ymm4, %ymm10
        vpandn  %ymm4, %ymm5, %ymm11

        /* lo = lo mask ? mid + 1 : lo ;  hi = hi mask ? mid : hi */
        vpblendvb %ymm10, %ymm8, %ymm0, %ymm0
        vpblendvb %ymm11, %ymm6, %ymm1, %ymm1

        decq    %r11
        jnz     .Lvinner

        vmovdqu %ymm0, (%r13)                 /* four lower bounds */
        addq    $32, %r12
        addq    $32, %r13
        decq    %r14
        jnz     .Lvloop

.Lscalar:
        testq   %r8, %r8
        jz      .Ldone

        .p2align 4
.Lscalar_loop:
        movq    (%r12), %r9                   /* key */
        addq    $8, %r12
        xorl    %eax, %eax                    /* lo = 0 */
        movq    %rbp, %rcx                    /* hi = n */

        .p2align 4
.Lscalar_search:
        cmpq    %rcx, %rax                    /* lo ? hi */
        jae     .Lscalar_store
        leaq    (%rax,%rcx), %rdx
        shrq    $1, %rdx                      /* mid = (lo + hi) shr 1 */
        leaq    1(%rdx), %r10
        cmpq    (%rbx,%rdx,8), %r9            /* key ? sorted[mid] */
        cmovgq  %r10, %rax                    /* key larger : lo = mid + 1 */
        cmovleq %rdx, %rcx                    /* key not larger : hi = mid */
        jmp     .Lscalar_search

.Lscalar_store:
        movq    %rax, (%r13)
        addq    $8, %r13
        decq    %r8
        jnz     .Lscalar_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
