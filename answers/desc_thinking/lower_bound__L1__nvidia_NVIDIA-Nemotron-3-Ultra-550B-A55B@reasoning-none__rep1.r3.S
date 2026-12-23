.section .rodata
.align 32
one_vec:
    .quad 1, 1, 1, 1
all_ones_vec:
    .quad -1, -1, -1, -1

.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    /* 
     * System V AMD64 ABI calling convention:
     * RDI = n (number of elements in sorted array)
     * RSI = sorted (pointer to sorted array of longs)
     * RDX = q (number of queries/keys)
     * RCX = keys (pointer to keys array)
     * R8  = idx (pointer to output index array)
     */
    
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        /* r12 = n */
    movq %rsi, %r13        /* r13 = sorted */
    movq %rdx, %r14        /* r14 = q */
    movq %rcx, %r15        /* r15 = keys */
    movq %r8, %rbx         /* rbx = idx (output) */
    
    testq %r14, %r14
    jle .Ldone             /* if q <= 0, nothing to do */
    
    /* Load vector constants */
    vmovdqa one_vec(%rip), %ymm8       /* ymm8 = [1,1,1,1] */
    vmovdqa all_ones_vec(%rip), %ymm10 /* ymm10 = all 1s (-1) */
    
    /* 
     * Strategy: Process queries in batches of 4 using AVX2.
     * For each batch of 4 keys, perform parallel binary search.
     * We maintain 4 independent search ranges [low_i, high_i) for i=0..3
     */
    
.Lprocess_batch:
    cmpq $4, %r14
    jl .Lprocess_scalar    /* if less than 4 queries left, handle scalar */
    
    /* Load 4 keys */
    vmovdqu (%r15), %ymm0  /* load 4 keys (64-bit each) */
    
    /* Initialize search bounds for 4 parallel searches */
    /* low = 0, high = n for all 4 lanes */
    vxorpd %ymm1, %ymm1, %ymm1      /* ymm1 = low = [0,0,0,0] */
    vpbroadcastq %r12, %ymm2        /* ymm2 = high = [n,n,n,n] */
    
    /* Binary search loop */
.Lbinsearch_loop:
    /* mid = (low + high) / 2 */
    vpaddq %ymm1, %ymm2, %ymm3      /* ymm3 = low + high */
    vpsrlq $1, %ymm3, %ymm3         /* ymm3 = mid = (low + high) >> 1 */
    
    /* Check if low < high for any lane (continue while low < high) */
    vpcmpgtq %ymm1, %ymm2, %ymm4    /* ymm4 = (low > high) ? -1 : 0. Note: low <= high always, so this checks high < low (false) */
    /* We need mask for (low < high). vpcmpgtq a, b -> a > b. We want low < high -> high > low. */
    vpcmpgtq %ymm1, %ymm2, %ymm4    /* ymm4 = (high > low) ? -1 : 0 */
    vptest %ymm4, %ymm4             /* set ZF if all zeros (no lane has low < high) */
    jz .Lbinsearch_done             /* if all done (ZF=1), exit loop */
    
    /* Gather sorted[mid] for 4 lanes */
    /* Extract 128-bit halves */
    vextracti128 $0, %ymm3, %xmm5   /* xmm5 = mid[0], mid[1] */
    vextracti128 $1, %ymm3, %xmm6   /* xmm6 = mid[2], mid[3] */
    
    /* Lane 0 */
    vmovq %xmm5, %rax
    movq (%r13,%rax,8), %r8
    vmovq %r8, %xmm7
    
    /* Lane 1 */
    vpextrq $1, %xmm5, %rax
    movq (%r13,%rax,8), %r8
    vpinsrq $1, %r8, %xmm7, %xmm7
    
    /* Lane 2 */
    vmovq %xmm6, %rax
    movq (%r13,%rax,8), %r8
    vpinsrq $2, %r8, %xmm7, %xmm7
    
    /* Lane 3 */
    vpextrq $1, %xmm6, %rax
    movq (%r13,%rax,8), %r8
    vpinsrq $3, %r8, %xmm7, %xmm7
    
    vinserti128 $1, %xmm7, %ymm7, %ymm5  /* ymm5 = sorted[mid] for 4 lanes */
    
    /* Compare sorted[mid] >= keys */
    /* mask_ge = (sorted[mid] >= keys) = (sorted[mid] > keys) | (sorted[mid] == keys) */
    vpcmpgtq %ymm0, %ymm5, %ymm6    /* ymm6 = (keys > sorted[mid]) ? -1 : 0 -> (sorted[mid] < keys) */
    vpcmpeqq %ymm0, %ymm5, %ymm7    /* ymm7 = (keys == sorted[mid]) ? -1 : 0 */
    /* We want mask for (sorted[mid] >= keys). This is ~(sorted[mid] < keys) */
    vpxor %ymm6, %ymm10, %ymm6      /* ymm6 = ~(sorted[mid] < keys) = (sorted[mid] >= keys) */
    
    /* Update bounds using bitwise logic (branchless): */
    /* if (sorted[mid] >= keys) high = mid; else low = mid + 1; */
    /* high = (high & ~mask) | (mid & mask) */
    /* low  = (low  &  mask) | ((mid+1) & ~mask) */
    
    vpxor %ymm6, %ymm10, %ymm9      /* ymm9 = ~mask (sorted[mid] < keys) */
    
    vpandn %ymm6, %ymm2, %ymm11     /* ymm11 = high & ~mask */
    vpand %ymm6, %ymm3, %ymm12      /* ymm12 = mid & mask */
    vpor %ymm11, %ymm12, %ymm2      /* ymm2 = high' */
    
    vpaddq %ymm3, %ymm8, %ymm11     /* ymm11 = mid + 1 */
    vpand %ymm9, %ymm1, %ymm12      /* ymm12 = low & ~mask (wait, logic check) */
    /* low' = (low & mask) | ((mid+1) & ~mask) */
    vpand %ymm6, %ymm1, %ymm1       /* ymm1 = low & mask */
    vpand %ymm9, %ymm11, %ymm11     /* ymm11 = (mid+1) & ~mask */
    vpor %ymm1, %ymm11, %ymm1       /* ymm1 = low' */
    
    jmp .Lbinsearch_loop
    
.Lbinsearch_done:
    /* Store results: low contains the answer for each lane */
    vmovdqu %ymm1, (%rbx)
    
    /* Advance pointers */
    addq $32, %r15        /* keys += 4 */
    addq $32, %rbx        /* idx += 4 */
    subq $4, %r14         /* q -= 4 */
    jmp .Lprocess_batch
    
.Lprocess_scalar:
    /* Handle remaining 1-3 queries with scalar binary search */
    vzeroupper            /* Avoid AVX-SSE transition penalty */
    testq %r14, %r14
    jz .Ldone
    
.Lscalar_loop:
    movq (%r15), %rdi     /* load key */
    
    /* Scalar binary search for lower_bound */
    xorl %eax, %eax       /* low = 0 */
    movq %r12, %rsi       /* high = n */
    
.Lscalar_binsearch:
    cmpq %rsi, %rax
    jge .Lscalar_found
    leaq (%rax,%rsi), %rdx
    shrq $1, %rdx         /* mid = (low + high) / 2 */
    movq (%r13,%rdx,8), %rcx  /* sorted[mid] */
    cmpq %rdi, %rcx
    jge .Lscalar_high     /* if sorted[mid] >= key, high = mid */
    leaq 1(%rdx), %rax    /* low = mid + 1 */
    jmp .Lscalar_binsearch
    
.Lscalar_high:
    movq %rdx, %rsi       /* high = mid */
    jmp .Lscalar_binsearch
    
.Lscalar_found:
    movq %rax, (%rbx)     /* store result */
    
    addq $8, %r15
    addq $8, %rbx
    decq %r14
    jnz .Lscalar_loop
    
.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
