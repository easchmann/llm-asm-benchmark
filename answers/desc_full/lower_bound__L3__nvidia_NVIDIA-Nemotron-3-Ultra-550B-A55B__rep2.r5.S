/* lower_bound.S - vectorized lower_bound using SSE4.1 (2 keys per iter) with manual gather */
.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Save callee-saved registers */
    pushq   %r12
    pushq   %r13

    /* Stack frame: 48 bytes for constants and mid storage (16-byte aligned) */
    subq    $48, %rsp

    /* Set up constants on stack */
    /* const_one at -16(%rsp): two 64-bit 1s */
    movq    $1, %rax
    movq    %rax, %xmm0
    punpcklqdq %xmm0, %xmm0         /* duplicate to 128-bit */
    movdqa  %xmm0, -16(%rsp)        /* store const_one */

    /* const_all1 at -32(%rsp): all bits 1 (64-bit -1) */
    pcmpeqd %xmm0, %xmm0            /* all 32-bit elements = -1 -> 64-bit -1 */
    movdqa  %xmm0, -32(%rsp)        /* store const_all1 */

    /* mid storage at -48(%rsp) */

    /* Copy arguments to volatile registers */
    movq    %rdx, %r12              /* q */
    movq    %rcx, %r10              /* keys */
    movq    %r8,  %r11              /* idx */

    /* Number of full 2-element vectors */
    movq    %r12, %rax
    shrq    $1, %rax                /* rax = q / 2 */
    testq   %rax, %rax
    jz      .Lremainder

    /* Process vectors of 2 keys */
.Lvector_loop:
    movdqu  (%r10), %xmm0           /* load 2 keys */
    xorpd   %xmm1, %xmm1            /* low = 0 */
    movq    %rdi, %rax
    movq    %rax, %xmm2
    punpcklqdq %xmm2, %xmm2         /* high = n (broadcast) */

    /* Binary search loop */
.Lbinsearch:
    movdqa  %xmm2, %xmm3            /* copy high */
    pcmpgtq %xmm1, %xmm3            /* high > low (signed) */
    movmskpd %xmm3, %eax
    testl   %eax, %eax
    jz      .Lbinsearch_done

    /* mid = (low + high) / 2 */
    movdqa  %xmm1, %xmm3            /* low */
    paddq   %xmm2, %xmm3            /* low + high */
    psrlq   $1, %xmm3               /* mid */

    /* Save mid to stack for gather */
    movdqa  %xmm3, -48(%rsp)

    /* Manual gather: load sorted[mid] for 2 indices */
    movq    -48(%rsp), %rcx         /* mid0 */
    movq    -40(%rsp), %rdx         /* mid1 */
    movq    (%rsi, %rcx, 8), %rcx   /* sorted[mid0] */
    movq    (%rsi, %rdx, 8), %rdx   /* sorted[mid1] */

    /* Pack vals into %xmm4 */
    movq    %rcx, %xmm4
    movq    %rdx, %xmm5
    punpcklqdq %xmm5, %xmm4         /* %xmm4 = val0 | (val1<<64) */

    /* cmp = (keys > vals) for lower_bound */
    movdqa  %xmm0, %xmm6            /* copy keys */
    pcmpgtq %xmm4, %xmm6            /* %xmm6 = (key > val) */

    /* mid + 1 */
    movdqa  %xmm3, %xmm7            /* mid */
    paddq   -16(%rsp), %xmm7        /* mid + 1 */

    /* low = cmp ? mid+1 : low */
    movdqa  %xmm6, %xmm3            /* cmp */
    pand    %xmm7, %xmm3            /* mid+1 & cmp */
    pandn   %xmm6, %xmm1            /* low & ~cmp */
    por     %xmm3, %xmm1            /* new low */

    /* high = cmp ? high : mid */
    movdqa  -48(%rsp), %xmm3        /* mid */
    movdqa  %xmm2, %xmm7            /* high */
    pand    %xmm6, %xmm7            /* high & cmp */
    pandn   %xmm6, %xmm3            /* mid & ~cmp */
    por     %xmm3, %xmm7            /* new high */
    movdqa  %xmm7, %xmm2

    jmp     .Lbinsearch

.Lbinsearch_done:
    movdqu  %xmm1, (%r11)           /* store 2 indices */
    addq    $16, %r10
    addq    $16, %r11
    decq    %rax
    jnz     .Lvector_loop

    /* Process remaining 0-1 keys with scalar binary search */
.Lremainder:
    movq    %r12, %r13
    andq    $1, %r13
    testq   %r13, %r13
    jz      .Ldone

.Lscalar_loop:
    movq    (%r10), %rax            /* key */
    xorq    %rcx, %rcx              /* low = 0 */
    movq    %rdi, %rdx              /* high = n */

.Lscalar_binsearch:
    cmpq    %rcx, %rdx
    jle     .Lscalar_done           /* exit if low >= high */

    leaq    (%rcx,%rdx), %r8
    shrq    %r8                     /* mid = (low+high)/2 */
    movq    (%rsi,%r8,8), %r9       /* sorted[mid] */
    cmpq    %rax, %r9
    jl      .Lscalar_low            /* if sorted[mid] < key */

    movq    %r8, %rdx               /* high = mid */
    jmp     .Lscalar_binsearch

.Lscalar_low:
    leaq    1(%r8), %rcx            /* low = mid + 1 */
    jmp     .Lscalar_binsearch

.Lscalar_done:
    movq    %rcx, (%r11)            /* store index */
    addq    $8, %r10
    addq    $8, %r11
    decq    %r13
    jnz     .Lscalar_loop

.Ldone:
    addq    $48, %rsp
    popq    %r13
    popq    %r12
    retq

.size lower_bound, .-lower_bound
