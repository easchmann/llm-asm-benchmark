/* lower_bound.S - vectorized lower_bound using AVX2 with manual gather, callee-saved YMM avoided */
.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Callee-saved register */
    pushq   %r12

    /* Stack frame for constants and mid storage (160 bytes) */
    subq    $160, %rsp

    /* Set up constants on stack: const1 (all 1s) at -64(%rsp), const_all1 (all -1) at -96(%rsp) */
    movq    $1, %rax
    vmovq   %rax, %xmm0
    vpunpcklqdq %xmm0, %xmm0, %xmm0      /* duplicate to 128-bit */
    vinserti128 $1, %xmm0, %ymm0, %ymm0  /* broadcast to 256-bit */
    vmovdqa %ymm0, -64(%rsp)             /* store const1 */

    vpcmpeqq %ymm0, %ymm0, %ymm0         /* all ones */
    vmovdqa %ymm0, -96(%rsp)             /* store const_all1 */

    /* Copy arguments to volatile registers */
    movq    %rdx, %r9          /* q */
    movq    %rcx, %r10         /* keys */
    movq    %r8,  %r11         /* idx */

    /* Number of full 4-element vectors */
    movq    %r9, %rax
    shrq    $2, %rax           /* rax = q / 4 */
    testq   %rax, %rax
    jz      .Lremainder

    /* Process vectors of 4 keys */
.Lvector_loop:
    vmovdqu (%r10), %ymm0      /* load 4 keys */
    vxorpd  %ymm1, %ymm1, %ymm1 /* low = 0 */
    vpbroadcastq %rdi, %ymm2   /* high = n */

    /* Binary search loop */
.Lbinsearch:
    vpcmpgtq %ymm1, %ymm2, %ymm3   /* high > low (signed) */
    vmovmskpd %ymm3, %eax
    testl   %eax, %eax
    jz      .Lbinsearch_done

    vpaddq  %ymm1, %ymm2, %ymm3    /* low + high */
    vpsrlq  $1, %ymm3, %ymm3       /* mid = (low+high)/2 */

    /* Save mid to stack */
    vmovdqu %ymm3, -32(%rsp)

    /* Manual gather: load sorted[mid] for 4 indices in %ymm3 */
    vextracti128 $0, %ymm3, %xmm4
    vpextrq $0, %xmm4, %rcx
    vpextrq $1, %xmm4, %rdx
    vextracti128 $1, %ymm3, %xmm4
    vpextrq $0, %xmm4, %r8
    vpextrq $1, %xmm4, %r9

    movq (%rsi, %rcx, 8), %rcx
    movq (%rsi, %rdx, 8), %rdx
    movq (%rsi, %r8, 8), %r8
    movq (%rsi, %r9, 8), %r9

    vmovq %rcx, %xmm4
    vpinsrq $1, %rdx, %xmm4, %xmm4
    vmovq %r8, %xmm5
    vpinsrq $1, %r9, %xmm5, %xmm5
    vinserti128 $1, %xmm5, %ymm4, %ymm4  /* %ymm4 = sorted[mid] */

    /* cmp = (keys > vals) for lower_bound */
    vpcmpgtq %ymm0, %ymm4, %ymm5        /* key > vals? */

    /* mid+1 */
    vmovdqa -64(%rsp), %ymm4            /* load const1 */
    vpaddq  %ymm3, %ymm4, %ymm3         /* %ymm3 = mid+1 */

    /* low = cmp ? mid+1 : low */
    vmovdqa -96(%rsp), %ymm4            /* load const_all1 */
    vpxor   %ymm5, %ymm4, %ymm4         /* %ymm4 = ~cmp */
    vpand   %ymm3, %ymm5, %ymm3         /* %ymm3 = mid+1 & cmp */
    vpand   %ymm1, %ymm4, %ymm4         /* %ymm4 = low & ~cmp */
    vpor    %ymm3, %ymm4, %ymm1         /* %ymm1 = new low */

    /* high = cmp ? high : mid */
    vmovdqu -32(%rsp), %ymm3            /* load mid */
    vmovdqa -96(%rsp), %ymm4            /* load const_all1 */
    vpxor   %ymm5, %ymm4, %ymm4         /* %ymm4 = ~cmp */
    vpand   %ymm2, %ymm5, %ymm5         /* %ymm5 = high & cmp */
    vpand   %ymm3, %ymm4, %ymm3         /* %ymm3 = mid & ~cmp */
    vpor    %ymm5, %ymm3, %ymm2         /* %ymm2 = new high */

    jmp     .Lbinsearch

.Lbinsearch_done:
    vmovdqu %ymm1, (%r11)      /* store 4 indices */
    addq    $32, %r10
    addq    $32, %r11
    decq    %rax
    jnz     .Lvector_loop

    /* Process remaining 0-3 keys with scalar binary search */
.Lremainder:
    movq    %r9, %r12
    andq    $3, %r12
    testq   %r12, %r12
    jz      .Ldone

.Lscalar_loop:
    movq    (%r10), %rax           /* key */
    xorq    %rcx, %rcx             /* low = 0 */
    movq    %rdi, %rdx             /* high = n */

.Lscalar_binsearch:
    cmpq    %rcx, %rdx
    jle     .Lscalar_done          /* exit if low >= high */

    leaq    (%rcx,%rdx), %r8
    shrq    %r8                    /* mid = (low+high)/2 */
    movq    (%rsi,%r8,8), %r9      /* sorted[mid] */
    cmpq    %rax, %r9
    jl      .Lscalar_low           /* if sorted[mid] < key */

    movq    %r8, %rdx              /* high = mid */
    jmp     .Lscalar_binsearch

.Lscalar_low:
    leaq    1(%r8), %rcx           /* low = mid + 1 */
    jmp     .Lscalar_binsearch

.Lscalar_done:
    movq    %rcx, (%r11)           /* store index */
    addq    $8, %r10
    addq    $8, %r11
    decq    %r12
    jnz     .Lscalar_loop

.Ldone:
    addq    $160, %rsp
    popq    %r12
    retq

.size lower_bound, .-lower_bound
