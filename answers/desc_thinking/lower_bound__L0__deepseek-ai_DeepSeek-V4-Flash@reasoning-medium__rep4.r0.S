/* file: lower_bound.S */
    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /* Save callee-saved registers we may use */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   rdi = n
     *   rsi = sorted
     *   rdx = q
     *   rcx = keys
     *   r8  = idx
     */
    xorq    %r9, %r9            /* t = 0 */

    /* Vectorised part: process 4 keys at a time using AVX2 */
    movq    %rdx, %rax
    shrq    $2, %rax            /* number of 4-key groups */
    testq   %rax, %rax
    jz      .Lscalar_start

.Lvec_group_loop:
    /* Load 4 keys */
    vmovdqu (%rcx,%r9,8), %ymm2 /* ymm2 = { key[t..t+3] } */

    /* Initialise lo=0, hi=n, one=1 */
    vpxor   %ymm0, %ymm0, %ymm0    /* lo = 0 */
    vmovq   %rdi, %xmm1
    vpbroadcastq %xmm1, %ymm1      /* hi = n */

    movl    $1, %r10d
    vmovq   %r10, %xmm7
    vpbroadcastq %xmm7, %ymm7      /* one = 1 */

.Lvec_inner:
    /* active_mask = hi > lo  (i.e. lo < hi) */
    vpcmpgtq %ymm0, %ymm1, %ymm6
    vptest  %ymm6, %ymm6
    jz      .Lvec_done

    /* mid = lo + ((hi - lo) >> 1) */
    vpsubq  %ymm0, %ymm1, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm0, %ymm3, %ymm3

    /* gather sorted[mid] for active lanes */
    vmovdqa %ymm6, %ymm8        /* mask for gather */
    vpgatherqq %ymm8, (%rsi,%ymm3,8), %ymm4   /* ymm4 = sorted[mid] */

    /* less_mask = (key > sorted[mid]) i.e. sorted[mid] < key */
    vpcmpgtq %ymm4, %ymm2, %ymm5

    /* lo1 = mid + 1 */
    vpaddq  %ymm7, %ymm3, %ymm9

    /* temporary blended values */
    vblendvpd %ymm5, %ymm0, %ymm9, %ymm10  /* lo_less = less ? lo1 : lo */
    vblendvpd %ymm5, %ymm3, %ymm1, %ymm11  /* hi_less = less ? hi  : mid */

    /* update lo and hi only for active lanes */
    vblendvpd %ymm6, %ymm0, %ymm10, %ymm0  /* lo = active ? lo_less : lo */
    vblendvpd %ymm6, %ymm1, %ymm11, %ymm1  /* hi = active ? hi_less : hi */

    jmp     .Lvec_inner

.Lvec_done:
    /* Store four results */
    vmovdqu %ymm0, (%r8,%r9,8)

    addq    $4, %r9
    decq    %rax
    jnz     .Lvec_group_loop

.Lscalar_start:
    /* Handle remaining keys with scalar binary search */
    cmpq    %rdx, %r9
    jge     .Ldone

.Lscalar_loop:
    /* Load key */
    movq    (%rcx,%r9,8), %r11  /* key = keys[t] */

    /* Binary search: lo = 0, hi = n */
    xorl    %r12d, %r12d        /* lo = 0 */
    movq    %rdi, %r13          /* hi = n */

.Lscalar_inner:
    cmpq    %r13, %r12
    jge     .Lscalar_store

    /* mid = lo + (hi - lo) / 2 */
    movq    %r13, %rax
    subq    %r12, %rax
    shrq    %rax
    addq    %r12, %rax          /* rax = mid */
    movq    %rax, %r14

    /* if (sorted[mid] < key) lo = mid+1 else hi = mid */
    movq    (%rsi,%r14,8), %r15
    cmpq    %r11, %r15
    jge     .Lscalar_else
    leaq    1(%r14), %r12
    jmp     .Lscalar_inner

.Lscalar_else:
    movq    %r14, %r13
    jmp     .Lscalar_inner

.Lscalar_store:
    movq    %r12, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lscalar_loop

.Ldone:
    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
