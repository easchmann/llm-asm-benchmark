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

    /* Prepare vector constants */
    vpcmpeqq %ymm6, %ymm6, %ymm6        /* ymm6 = all ones (64-bit lanes) */
    mov      %rbx, %rax
    vmovq    %rax, %xmm7
    vpbroadcastq %xmm7, %ymm7           /* ymm7 = broadcast n (64-bit, 4 lanes) */
    mov      $1, %eax
    vmovd    %eax, %xmm8
    vpbroadcastq %xmm8, %ymm8           /* ymm8 = broadcast 1 (64-bit, 4 lanes) */

    /* Process queries in chunks of 4 (AVX2) */
    mov      %r15, %rax                 /* q */
    shr      $2, %rax                   /* q / 4 */
    test     %rax, %rax
    jz       .Lscalar_remainder

.Lvector_loop:
    /* Load 4 keys (64-bit each) */
    vmovdqu  (%r13), %ymm0              /* ymm0 = keys[0..3] */

    /* Initialize low = 0, high = n (64-bit indices, 4 lanes) */
    vxorpd   %ymm1, %ymm1, %ymm1        /* ymm1 = low = 0 */
    vmovdqa  %ymm7, %ymm2               /* ymm2 = high = n */

    /* Binary search loop */
.Lbsearch_loop:
    /* mid = (low + high) >> 1 (64-bit arithmetic) */
    vpaddq   %ymm1, %ymm2, %ymm3        /* ymm3 = low + high */
    vpsrlq   $1, %ymm3, %ymm3           /* ymm3 = mid */

    /* Gather sorted[mid] using 64-bit indices (ymm3) */
    vmovdqa  %ymm6, %ymm4               /* prepare gather mask (all ones) in destination */
    vpgatherqq (%r12, %ymm3, 8), %ymm4, %ymm4  /* ymm4 = sorted[mid] (4x64-bit values) */

    /* mask = (gathered >= keys) as 64-bit mask */
    vpcmpgtq %ymm0, %ymm4, %ymm5        /* ymm5 = (keys > gathered) */
    vpxor    %ymm6, %ymm5, %ymm5        /* ymm5 = (gathered >= keys) */

    /* mid+1 in ymm9 (temporary) */
    vpaddq   %ymm8, %ymm3, %ymm9        /* ymm9 = mid + 1 */

    /* high = blend(high, mid, mask) = (high & ~mask) | (mid & mask) */
    vpandn   %ymm5, %ymm2, %ymm2        /* high & ~mask */
    vpand    %ymm5, %ymm3, %ymm3        /* mid & mask (destroys mid) */
    vpor     %ymm3, %ymm2, %ymm2        /* new high */

    /* low = blend(low, mid+1, ~mask) = (low & mask) | ((mid+1) & ~mask) */
    vpand    %ymm5, %ymm1, %ymm1        /* low & mask */
    vpandn   %ymm5, %ymm9, %ymm9        /* (mid+1) & ~mask */
    vpor     %ymm9, %ymm1, %ymm1        /* new low */

    /* Loop condition: any lane with high > low? */
    vpcmpgtq %ymm1, %ymm2, %ymm5        /* ymm5 = (high > low) as 64-bit mask */
    vptest   %ymm5, %ymm5
    jnz      .Lbsearch_loop

    /* Store 4 64-bit indices from ymm1 */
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
    cmp      %r9, %r11                  /* val - key */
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

.size lower_bound, .-lower_bound
