        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n */
        movq    %rsi, %r13              /* r13 = sorted */
        movq    %rdx, %r14              /* r14 = q */
        movq    %rcx, %r15              /* r15 = keys */
        movq    %r8,  %rbx              /* rbx = idx */

        /* rbp = largest power of two not exceeding n.  n >= 1. */
        bsrq    %r12, %rcx
        movl    $1, %ebp
        shlq    %cl, %rbp

        /* rdi = q rounded down to a multiple of four; rsi = j. */
        movq    %r14, %rdi
        andq    $-4, %rdi
        xorl    %esi, %esi

        vmovq   %r12, %xmm2
        vpbroadcastq %xmm2, %ymm2       /* ymm2 = { n, n, n, n } */

.Lvector_outer:
        cmpq    %rdi, %rsi
        jge     .Ltail_loop

        vmovdqu (%r15,%rsi,8), %ymm0    /* four keys */
        vpxor   %ymm1, %ymm1, %ymm1     /* four positions, initially zero */
        movq    %rbp, %r10              /* current step b */

.Lvector_step:
        testq   %r10, %r10
        je      .Lvector_store

        vmovq   %r10, %xmm3
        vpbroadcastq %xmm3, %ymm3       /* b in every lane */

        leaq    -1(%r10), %rax
        vmovq   %rax, %xmm4
        vpbroadcastq %xmm4, %ymm4       /* b - 1 in every lane */

        /* A probe is valid iff b <= n-p, i.e. n-p > b-1. */
        vpsubq  %ymm1, %ymm2, %ymm5
        vpcmpgtq %ymm4, %ymm5, %ymm6

        /* Probe index is p+b-1.  Invalid lanes are masked below. */
        vpaddq  %ymm4, %ymm1, %ymm7
        vmovdqa %ymm6, %ymm8
        vpgatherqq %ymm8, (%r13,%ymm7,8), %ymm9

        /* Update only valid lanes for which sorted[index] < key. */
        vpcmpgtq %ymm9, %ymm0, %ymm10
        vpand   %ymm6, %ymm10, %ymm11
        vpand   %ymm3, %ymm11, %ymm12
        vpaddq  %ymm12, %ymm1, %ymm1

        shrq    $1, %r10
        jmp     .Lvector_step

.Lvector_store:
        vmovdqu %ymm1, (%rbx,%rsi,8)
        addq    $4, %rsi
        jmp     .Lvector_outer

        /* Conventional scalar lower_bound for the final zero to three keys. */
.Ltail_loop:
        cmpq    %r14, %rsi
        jge     .Lfinished

        movq    (%r15,%rsi,8), %r8      /* key */
        xorl    %eax, %eax              /* lo = 0 */
        movq    %r12, %rdx              /* hi = n */

.Lscalar_search:
        cmpq    %rdx, %rax
        jge     .Lscalar_store

        movq    %rdx, %rcx
        subq    %rax, %rcx
        shrq    $1, %rcx
        addq    %rax, %rcx              /* mid = lo + (hi-lo)/2 */

        movq    (%r13,%rcx,8), %r9
        cmpq    %r8, %r9
        jl      .Lscalar_advance        /* sorted[mid] < key */

        movq    %rcx, %rdx              /* hi = mid */
        jmp     .Lscalar_search

.Lscalar_advance:
        leaq    1(%rcx), %rax           /* lo = mid + 1 */
        jmp     .Lscalar_search

.Lscalar_store:
        movq    %rax, (%rbx,%rsi,8)
        incq    %rsi
        jmp     .Ltail_loop

.Lfinished:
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
