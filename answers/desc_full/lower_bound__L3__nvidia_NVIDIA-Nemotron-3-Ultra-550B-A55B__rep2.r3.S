/* lower_bound.S - vectorized lower_bound using AVX2 with manual gather */
.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Callee-saved register */
    pushq   %r12

    /* Constants: ymm8 = 1, ymm9 = all-ones */
    movq    $1, %rax
    vpbroadcastq %rax, %ymm8
    vpcmpeqq %ymm9, %ymm9, %ymm9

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
    vpcmpgtq %ymm1, %ymm2, %ymm3   /* high > low */
    vmovmskpd %ymm3, %eax
    testl   %eax, %eax
    jz      .Lbinsearch_done

    vpaddq  %ymm1, %ymm2, %ymm4    /* low + high */
    vpsrlq  $1, %ymm4, %ymm4       /* mid = (low+high)/2 */

    /* Manual gather: load sorted[mid] for 4 indices in %ymm4 */
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vextracti128 $0, %ymm4, %xmm7
    vpextrq $0, %xmm7, %rcx
    movq (%rsi, %rcx, 8), %rdx
    vpinsrq $0, %rdx, %xmm5, %xmm5
    vpextrq $1, %xmm7, %rcx
    movq (%rsi, %rcx, 8), %rdx
    vpinsrq $1, %rdx, %xmm5, %xmm5
    vextracti128 $1, %ymm4, %xmm7
    vpextrq $0, %xmm7, %rcx
    movq (%rsi, %rcx, 8), %rdx
    vpinsrq $0, %rdx, %xmm6, %xmm6
    vpextrq $1, %xmm7, %rcx
    movq (%rsi, %rcx, 8), %rdx
    vpinsrq $1, %rdx, %xmm6, %xmm6
    vinserti128 $1, %xmm6, %ymm5, %ymm5  /* %ymm5 = sorted[mid] */

    /* cmp = (keys > vals) for lower_bound */
    vpcmpgtq %ymm0, %ymm5, %ymm6        /* key > vals? */

    vpaddq  %ymm4, %ymm8, %ymm7         /* mid + 1 */

    /* low = (cmp & (mid+1)) | (~cmp & low) */
    vpxor   %ymm6, %ymm9, %ymm10        /* ~cmp */
    vpand   %ymm7, %ymm6, %ymm11        /* (mid+1) & cmp */
    vpand   %ymm1, %ymm10, %ymm12       /* low & ~cmp */
    vpor    %ymm11, %ymm12, %ymm1       /* new low */

    /* high = (~cmp & mid) | (cmp & high) */
    vpand   %ymm4, %ymm10, %ymm11       /* mid & ~cmp */
    vpand   %ymm2, %ymm6, %ymm12        /* high & cmp */
    vpor    %ymm11, %ymm12, %ymm2       /* new high */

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
    popq    %r12
    retq

.size lower_bound, .-lower_bound
