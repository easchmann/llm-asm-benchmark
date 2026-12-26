/* lower_bound.S - AVX2 implementation of lower_bound for long arrays */
/* Calling convention: System V AMD64 ABI */
/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) */
/* RDI=n, RSI=sorted, RDX=q, RCX=keys, R8=idx */

#if defined(__linux__)
.section .text
#else
.section __TEXT,__text,regular,pure_instructions
#endif

.globl lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    /* Prologue: save callee-saved registers and align stack to 16 bytes */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            /* 6*8+8 = 56 bytes, keeps 16-byte alignment */

    /* Move arguments to callee-saved registers */
    mov     %rdi, %rbx          /* n */
    mov     %rsi, %r12          /* sorted */
    mov     %rdx, %r15          /* q */
    mov     %rcx, %r13          /* keys */
    mov     %r8,  %r14          /* idx */

    /* If n > INT_MAX, fall back to pure scalar implementation (vpgatherdq needs 32-bit indices) */
    cmp     $0x7fffffff, %rbx
    ja      .Lscalar_all

    /* Prepare vector constants */
    vpcmpeqq %ymm6, %ymm6, %ymm6        /* ymm6 = all ones (64-bit lanes) */
    vpcmpeqd %xmm7, %xmm7, %xmm7        /* xmm7 = all ones (32-bit lanes) */
    vpsrld   $31, %xmm7, %xmm7          /* xmm7 = broadcast 1 (32-bit) */
    mov      %ebx, %eax                 /* n fits in 32 bits here */
    vmovd    %eax, %xmm8
    vpbroadcastd %xmm8, %xmm8           /* xmm8 = broadcast n (32-bit, 4 lanes) */

    /* Process queries in chunks of 4 (AVX2) */
    mov      %r15, %rax                 /* q */
    shr      $2, %rax                   /* q / 4 */
    test     %rax, %rax
    jz       .Lscalar_remainder

.Lvector_loop:
    /* Load 4 keys (64-bit each) */
    vmovdqu  (%r13), %ymm0              /* ymm0 = keys[0..3] */

    /* Initialize low = 0, high = n (32-bit indices, 4 lanes) */
    vxorpd   %xmm1, %xmm1, %xmm1        /* xmm1 = low = 0 */
    vmovdqa  %xmm8, %xmm2               /* xmm2 = high = n */

    /* Binary search loop */
.Lbsearch_loop:
    /* mid = (low + high) >> 1 (32-bit arithmetic) */
    vpaddd   %xmm1, %xmm2, %xmm3        /* xmm3 = low + high */
    vpsrld   $1, %xmm3, %xmm3           /* xmm3 = mid */

    /* Gather sorted[mid] using 32-bit indices (xmm3) */
    vmovdqa  %ymm6, %ymm5               /* prepare gather mask (all ones for 4 lanes) */
    vpgatherdq (%r12, %xmm3, 8), %ymm5, %ymm4  /* ymm4 = sorted[mid] (4x64-bit values) */

    /* mask = (gathered >= keys) as 64-bit mask */
    vpcmpgtq %ymm0, %ymm4, %ymm5        /* ymm5 = (keys > gathered) */
    vpxor    %ymm6, %ymm5, %ymm5        /* ymm5 = (gathered >= keys) */

    /* Convert 64-bit mask to 32-bit mask (lower 4 lanes) */
    vextractf128 $0, %ymm5, %xmm5       /* xmm5 = lower 4 lanes of 64-bit mask */
    vpsrad   $31, %xmm5, %xmm5          /* xmm5 = 32-bit all-ones/zeros mask */

    /* mid+1 in xmm9 (temporary) */
    vpaddd   %xmm7, %xmm3, %xmm9        /* xmm9 = mid + 1 */

    /* ~mask in xmm4 */
    vpxor    %xmm7, %xmm5, %xmm4        /* xmm4 = ~mask (32-bit) */

    /* high = blend(high, mid, mask) = (high & ~mask) | (mid & mask) */
    vpandn   %xmm5, %xmm2, %xmm2        /* high & ~mask */
    vpand    %xmm5, %xmm3, %xmm3        /* mid & mask (destroys mid) */
    vpor     %xmm3, %xmm2, %xmm2        /* new high */

    /* low = blend(low, mid+1, ~mask) = (low & mask) | ((mid+1) & ~mask) */
    vpand    %xmm5, %xmm1, %xmm1        /* low & mask */
    vpand    %xmm4, %xmm9, %xmm9        /* (mid+1) & ~mask */
    vpor     %xmm9, %xmm1, %xmm1        /* new low */

    /* Loop condition: any lane with high > low? */
    vpcmpgtd %xmm1, %xmm2, %xmm5        /* xmm5 = (high > low) as 32-bit mask */
    vptest   %xmm5, %xmm5
    jnz      .Lbsearch_loop

    /* Convert 4 32-bit indices in xmm1 to 4 64-bit and store */
    vpmovzxdq %xmm1, %ymm1              /* zero-extend 4x32 to 4x64 */
    vmovdqu  %ymm1, (%r14)              /* store 4 indices */

    /* Advance pointers */
    add      $32, %r13                  /* keys += 4*8 */
    add      $32, %r14                  /* idx  += 4*8 */
    dec      %rax
    jnz      .Lvector_loop

/* Handle remaining 1-3 queries with scalar binary search */
.Lscalar_remainder:
    mov      %r15, %rcx                 /* q */
    and      $3, %rcx                   /* q % 4 */
    test     %rcx, %rcx
    jz       .Ldone

.Lscalar_loop:
    mov      (%r13), %r9                /* key */
    xor      %rax, %rax                 /* low = 0 */
    mov      %rbx, %r10                 /* high = n */

.Lscalar_bsearch:
    cmp      %r10, %rax
    jge      .Lscalar_done              /* if low >= high, done */
    mov      %rax, %rdx
    add      %r10, %rdx
    shr      %rdx                       /* mid = (low + high) / 2 */
    mov      (%r12, %rdx, 8), %r11      /* val = sorted[mid] */
    cmp      %r11, %r9
    cmovge   %rdx, %r10                 /* if (val >= key) high = mid */
    lea      1(%rdx), %rdx
    cmovl    %rdx, %rax                 /* else low = mid + 1 */
    jmp      .Lscalar_bsearch

.Lscalar_done:
    mov      %rax, (%r14)               /* idx[i] = low */
    add      $8, %r13
    add      $8, %r14
    dec      %rcx
    jnz      .Lscalar_loop

.Ldone:
    /* Epilogue */
    add      $8, %rsp
    pop      %r15
    pop      %r14
    pop      %r13
    pop      %r12
    pop      %rbx
    pop      %rbp
    ret

/* Scalar fallback for n > INT_MAX */
.Lscalar_all:
    mov      %r15, %rcx                 /* q */
    test     %rcx, %rcx
    jz       .Ldone

.Lscalar_all_loop:
    mov      (%r13), %r9                /* key */
    xor      %rax, %rax                 /* low = 0 */
    mov      %rbx, %r10                 /* high = n */

.Lscalar_all_bsearch:
    cmp      %r10, %rax
    jge      .Lscalar_all_done
    mov      %rax, %rdx
    add      %r10, %rdx
    shr      %rdx
    mov      (%r12, %rdx, 8), %r11
    cmp      %r11, %r9
    cmovge   %rdx, %r10
    lea      1(%rdx), %rdx
    cmovl    %rdx, %rax
    jmp      .Lscalar_all_bsearch

.Lscalar_all_done:
    mov      %rax, (%r14)
    add      $8, %r13
    add      $8, %r14
    dec      %rcx
    jnz      .Lscalar_all_loop
    jmp      .Ldone

.size lower_bound, .-lower_bound
