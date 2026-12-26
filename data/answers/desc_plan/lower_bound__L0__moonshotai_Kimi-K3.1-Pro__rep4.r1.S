    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx
    xorl    %r9d, %r9d              /* t = 0 */

    /* YMM9 = {1,1,1,1}, YMM10 = {n,n,n,n}. */
    movl    $1, %eax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm9
    vmovq   %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm10

.Lvector_test:
    movq    %rdx, %rax
    subq    %r9, %rax               /* q - t */
    cmpq    $4, %rax
    jl      .Ltail_test

    vmovdqu (%rcx,%r9,8), %ymm2     /* four keys */
    vpxor   %ymm0, %ymm0, %ymm0     /* lo = 0 */
    vmovdqa %ymm10, %ymm1           /* hi = n */

.Lsearch_iteration:
    /* YMM4 = active lanes, i.e. hi > lo. */
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vptest  %ymm4, %ymm4
    jz      .Lgroup_done

    /* mid = lo + ((hi - lo) >> 1). */
    vpsubq  %ymm0, %ymm1, %ymm11
    vpsrlq  $1, %ymm11, %ymm11
    vpaddq  %ymm0, %ymm11, %ymm3

    /* Give inactive lanes index zero; gather only active lanes. */
    vpand   %ymm4, %ymm3, %ymm3
    vmovdqa %ymm4, %ymm6
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm5

    /* YMM6 = active && (gathered value < key). */
    vpcmpgtq %ymm5, %ymm2, %ymm6
    vpand   %ymm4, %ymm6, %ymm6

    /* For those lanes, lo = mid + 1; all other lanes retain lo. */
    vpaddq  %ymm9, %ymm3, %ymm7
    vpand   %ymm6, %ymm7, %ymm7

    /*
     * AT&T vpandn source2, source1, destination computes
     * destination = ~source1 & source2.  Preserve lo where the
     * take-lo mask is clear.
     */
    vpandn  %ymm0, %ymm6, %ymm0
    vpor    %ymm7, %ymm0, %ymm0

    /* Else-active lanes take hi = mid; all other lanes retain hi. */
    vpxor   %ymm6, %ymm4, %ymm8
    vpand   %ymm8, %ymm3, %ymm3
    vpandn  %ymm1, %ymm8, %ymm1
    vpor    %ymm3, %ymm1, %ymm1

    jmp     .Lsearch_iteration

.Lgroup_done:
    vmovdqu %ymm0, (%r8,%r9,8)
    addq    $4, %r9
    jmp     .Lvector_test

.Ltail_test:
    cmpq    %rdx, %r9
    jge     .Ldone

.Lscalar_query:
    movq    (%rcx,%r9,8), %rbx      /* key */
    xorl    %r10d, %r10d            /* lo = 0 */
    movq    %rdi, %r11              /* hi = n */

.Lscalar_search:
    cmpq    %r11, %r10
    jge     .Lscalar_store

    movq    %r11, %rax
    subq    %r10, %rax
    shrq    $1, %rax
    addq    %r10, %rax              /* mid */

    cmpq    %rbx, (%rsi,%rax,8)
    jl      .Lscalar_set_lo         /* sorted[mid] < key */

    movq    %rax, %r11              /* hi = mid */
    jmp     .Lscalar_search

.Lscalar_set_lo:
    leaq    1(%rax), %r10           /* lo = mid + 1 */
    jmp     .Lscalar_search

.Lscalar_store:
    movq    %r10, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lscalar_query

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
