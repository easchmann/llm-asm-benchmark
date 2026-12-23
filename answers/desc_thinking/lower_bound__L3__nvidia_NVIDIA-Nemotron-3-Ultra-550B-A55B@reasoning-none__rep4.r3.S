/*
 * lower_bound - vectorized binary search implementation
 * 
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * 
 * For each key in keys[0..q-1], finds the first position in sorted[0..n-1]
 * where sorted[pos] >= key, or n if no such position exists.
 * Stores results in idx[0..q-1].
 * 
 * Uses AVX2 for 4 parallel binary searches.
 */
.section .text
.balign 32
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* 
     * Register assignment (System V AMD64 ABI):
     * RDI = n (size of sorted array)
     * RSI = sorted (pointer to sorted array)
     * RDX = q (number of keys)
     * RCX = keys (pointer to keys array)
     * R8  = idx (pointer to output array)
     */
    
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Move arguments to callee-saved registers for preservation */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = sorted */
    movq    %rdx, %r14        /* r14 = q */
    movq    %rcx, %r15        /* r15 = keys */
    /* r8 = idx (already in correct register) */
    
    /* Pre-load constant 1 vector */
    vmovdqa .LC_one(%rip), %ymm6
    
    /* Check if q < 4, handle with scalar code */
    cmpq    $4, %r14
    jl      .L_scalar_main
    
    /* Main vectorized loop - process 4 keys at a time */
    xorq    %rbx, %rbx        /* rbx = key index */
    .balign 16
.L_vec_loop:
    /* Load 4 keys */
    vmovdqu (%r15,%rbx,8), %ymm0
    
    /* Initialize low = 0, high = n for 4 lanes */
    vpxor   %ymm1, %ymm1, %ymm1        /* ymm1 = low (all zeros) */
    vpbroadcastq %r12, %ymm2           /* ymm2 = high = n */
    
    /* Binary search loop */
    .balign 16
.L_binsearch:
    /* mid = (low + high) >> 1 */
    vpaddq  %ymm1, %ymm2, %ymm3        /* ymm3 = low + high */
    vpsrlq  $1, %ymm3, %ymm3           /* ymm3 = mid */
    
    /* Check termination: all lanes have low == high */
    vpcmpeqq %ymm1, %ymm2, %ymm4       /* ymm4 = (low == high) per lane (all 1s if equal) */
    vpmovmskb %ymm4, %eax              /* eax = 0xFFFF if all 4 lanes done, else < 0xFFFF */
    cmp     $0xFFFF, %eax
    je      .L_binsearch_done          /* If all lanes done, exit */
    
    /* Gather sorted[mid] for 4 lanes - scalar fallback for gather */
    /* Extract mids to general registers */
    vmovq   %xmm3, %rax                /* mid[0] */
    vpextrq $1, %xmm3, %rcx            /* mid[1] */
    vpextrq $2, %xmm3, %rdx            /* mid[2] */
    vpextrq $3, %xmm3, %rsi            /* mid[3] */
    
    /* Load sorted[mid] values */
    movq    (%r13,%rax,8), %rax
    movq    (%r13,%rcx,8), %rcx
    movq    (%r13,%rdx,8), %rdx
    movq    (%r13,%rsi,8), %rsi
    
    /* Pack back to ymm register */
    vmovq   %rax, %xmm4
    vpinsrq $1, %rcx, %xmm4, %xmm4
    vpinsrq $2, %rdx, %xmm4, %xmm4
    vpinsrq $3, %rsi, %xmm4, %xmm4
    vinserti128 $1, %xmm4, %ymm4, %ymm4 /* zero-extend to ymm */
    
    /* Compare: sorted[mid] < key ? */
    vpcmpgtq %ymm4, %ymm0, %ymm5       /* ymm5 = (key > sorted[mid]) i.e., sorted[mid] < key */
    
    /* Update low = mid + 1 where sorted[mid] < key */
    vpaddq  %ymm3, %ymm6, %ymm7        /* ymm7 = mid + 1 */
    vblendvpd %ymm5, %ymm7, %ymm1, %ymm1  /* low = (sorted[mid] < key) ? mid+1 : low */
    
    /* Update high = mid where sorted[mid] >= key */
    vblendvpd %ymm5, %ymm2, %ymm3, %ymm2  /* high = (sorted[mid] < key) ? high : mid */
    
    jmp     .L_binsearch
    
.L_binsearch_done:
    /* Store results (low == high == answer) */
    vmovdqu %ymm1, (%r8,%rbx,8)
    
    addq    $4, %rbx
    cmpq    %r14, %rbx
    jl      .L_vec_loop
    
    /* Handle remaining keys (q % 4) */
    movq    %r14, %rcx        /* rcx = total keys q */
    subq    %rbx, %rcx        /* rcx = remaining count (q - processed) */
    jz      .L_done
    
    movq    %rbx, %r9         /* r9 = current key index (start of remainder) */
    .balign 16
.L_scalar_loop:
    movq    (%r15,%r9,8), %r10    /* r10 = key */
    xorq    %rax, %rax        /* low = 0 */
    movq    %r12, %rdx        /* high = n */
    
    .balign 16
.L_scalar_binsearch:
    cmpq    %rdx, %rax
    jge     .L_scalar_found
    
    leaq    (%rax,%rdx), %rsi
    shrq    $1, %rsi          /* mid = (low + high) / 2 */
    
    movq    (%r13,%rsi,8), %rdi    /* load sorted[mid] */
    cmpq    %r10, %rdi
    jl      .L_scalar_lt      /* sorted[mid] < key */
    
    /* sorted[mid] >= key: high = mid */
    movq    %rsi, %rdx
    jmp     .L_scalar_binsearch
    
.L_scalar_lt:
    /* sorted[mid] < key: low = mid + 1 */
    leaq    1(%rsi), %rax
    jmp     .L_scalar_binsearch
    
.L_scalar_found:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    decq    %rcx
    jnz     .L_scalar_loop
    
.L_done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.L_scalar_main:
    /* Scalar binary search for all keys (q < 4) */
    xorq    %rbx, %rbx        /* rbx = key index */
    movq    %r14, %rcx        /* rcx = remaining count = q */
    jmp     .L_scalar_loop

.size lower_bound, .-lower_bound

.section .rodata
.balign 32
.LC_one:
    .quad 1, 1, 1, 1

