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
    
    /* Check if low < high for any lane */
    vpcmpgtq %ymm2, %ymm1, %ymm4    /* ymm4 = (low > high) ? -1 : 0 */
    vptest %ymm4, %ymm4             /* test if all lanes have low >= high */
    jnz .Lbinsearch_done            /* if all done, exit loop */
    
    /* Gather sorted[mid] for 4 lanes */
    /* We need to do scalar loads since indices are different */
    vmovq %xmm3, %rax               /* extract mid[0] */
    movq (%r13,%rax,8), %r8         /* sorted[mid[0]] */
    vmovq %r8, %xmm5
    
    vpextrq $1, %ymm3, %rax         /* extract mid[1] */
    movq (%r13,%rax,8), %r8         /* sorted[mid[1]] */
    vmovq %r8, %xmm6
    vinserti128 $1, %xmm6, %ymm5, %ymm5
    
    vpextrq $2, %ymm3, %rax         /* extract mid[2] */
    movq (%r13,%rax,8), %r8         /* sorted[mid[2]] */
    vmovq %r8, %xmm6
    vinserti128 $1, %xmm6, %ymm5, %ymm5
    
    vpextrq $3, %ymm3, %rax         /* extract mid[3] */
    movq (%r13,%rax,8), %r8         /* sorted[mid[3]] */
    vmovq %r8, %xmm6
    vinserti128 $1, %xmm6, %ymm5, %ymm5
    
    /* Compare sorted[mid] >= keys */
    vpcmpgtq %ymm0, %ymm5, %ymm6    /* ymm6 = (sorted[mid] > keys) ? -1 : 0 */
    vpcmpeqq %ymm0, %ymm5, %ymm7    /* ymm7 = (sorted[mid] == keys) ? -1 : 0 */
    vpor %ymm6, %ymm7, %ymm6        /* ymm6 = (sorted[mid] >= keys) ? -1 : 0 */
    
    /* Update bounds:
     * if sorted[mid] >= keys: high = mid
     * else: low = mid + 1
     */
    vblendvpd %ymm6, %ymm3, %ymm2, %ymm2  /* high = blend(high, mid, mask) */
    
    /* low = mid + 1 where sorted[mid] < keys */
    vpaddq %ymm3, %ymm8, %ymm9      /* ymm9 = mid + 1 */
    vpxor %ymm6, %ymm10, %ymm11     /* ymm11 = ~mask (where sorted[mid] < keys) */
    vblendvpd %ymm11, %ymm1, %ymm9, %ymm1  /* low = blend(low, mid+1, ~mask) */
    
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
