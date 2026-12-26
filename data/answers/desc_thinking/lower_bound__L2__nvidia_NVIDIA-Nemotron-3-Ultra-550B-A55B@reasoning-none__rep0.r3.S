.section .text
.balign 16
.global lower_bound
.type lower_bound, @function
lower_bound:
    /* Arguments (System V AMD64 ABI):
       rdi = n (number of elements in sorted array)
       rsi = sorted (pointer to sorted array of longs)
       rdx = q (number of queries)
       rcx = keys (pointer to query keys)
       r8  = idx  (pointer to output indices)
    */

    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13       /* r13 = n */
    movq %rsi, %r12       /* r12 = sorted */
    movq %rdx, %r14       /* r14 = q */
    movq %rcx, %r15       /* r15 = keys */
    movq %r8, %rbp        /* rbp = idx */

    testq %r14, %r14
    jz .Ldone

    /* Check if we can use vectorized processing (q >= 4) */
    cmpq $4, %r14
    jl .Lscalar_loop

    /* Pre-load constant 1 vector in ymm7 */
    vpcmpeqd %ymm7, %ymm7, %ymm7   /* ymm7 = all 1s (0xFFFFFFFF) */
    vpsrlq $63, %ymm7, %ymm7       /* ymm7 = 1 in each 64-bit lane */

.Lvector_loop:
    /* Load 4 keys (256-bit = 4 x 64-bit) */
    vmovdqu (%r15), %ymm0          /* ymm0 = keys[t..t+3] */

    /* Broadcast n to all 4 lanes in ymm1 */
    vmovq %r13, %xmm1
    vpbroadcastq %xmm1, %ymm1      /* ymm1 = n */

    /* Initialize lo = 0 (ymm2), hi = n (ymm3) */
    vpxor %ymm2, %ymm2, %ymm2      /* lo = 0 */
    vmovdqa %ymm1, %ymm3           /* hi = n */

.Lvector_binary_search:
    /* mid = (lo + hi) >> 1 */
    vpaddq %ymm2, %ymm3, %ymm4     /* ymm4 = lo + hi */
    vpsrlq $1, %ymm4, %ymm4        /* ymm4 = mid */

    /* Check termination: lo >= hi */
    vpcmpgtq %ymm3, %ymm2, %ymm5   /* ymm5 = (lo > hi) ? -1 : 0 */
    vpcmpeqq %ymm2, %ymm3, %ymm6   /* ymm6 = (lo == hi) ? -1 : 0 */
    vpor %ymm5, %ymm6, %ymm5       /* ymm5 = (lo >= hi) ? -1 : 0 */
    vmovmskpd %ymm5, %eax          /* Extract sign bits (64-bit lanes) */
    testl %eax, %eax
    jnz .Lvector_store_results

    /* Load sorted[mid] for each lane */
    /* Calculate addresses: sorted + mid * 8 */
    vmovdqa %ymm4, %ymm5           /* Copy mid */
    vpsllq $3, %ymm5, %ymm5        /* mid * 8 */
    vpbroadcastq %r12, %ymm6       /* Broadcast sorted base address */
    vpaddq %ymm6, %ymm5, %ymm5     /* Addresses = sorted + mid*8 */

    /* Extract 4 addresses to GPRs and load values */
    vmovq %xmm5, %rax              /* Lane 0 */
    vpextrq $1, %xmm5, %rbx        /* Lane 1 */
    vpextrq $2, %xmm5, %rcx        /* Lane 2 */
    vpextrq $3, %xmm5, %rdx        /* Lane 3 */

    movq (%rax), %rax              /* Load sorted[mid0] */
    movq (%rbx), %rbx              /* Load sorted[mid1] */
    movq (%rcx), %rcx              /* Load sorted[mid2] */
    movq (%rdx), %rdx              /* Load sorted[mid3] */

    /* Pack loaded values back into ymm5 */
    vmovq %rax, %xmm5
    vpinsrq $1, %rbx, %xmm5, %xmm5
    vpinsrq $2, %rcx, %xmm5, %xmm5
    vpinsrq $3, %rdx, %xmm5, %xmm5

    /* Compare sorted[mid] >= key */
    /* ymm0 = keys, ymm5 = sorted[mid] */
    vpcmpgtq %ymm0, %ymm5, %ymm6   /* sorted[mid] > key */
    vpcmpeqq %ymm0, %ymm5, %ymm5   /* sorted[mid] == key (reuse ymm5) */
    vpor %ymm6, %ymm5, %ymm5       /* ymm5 = (sorted[mid] >= key) ? -1 : 0 (MASK) */

    /* Update bounds:
       If mask true: hi = mid
       Else: lo = mid + 1
    */
    vmovdqa %ymm4, %ymm6           /* ymm6 = mid */
    vpaddq %ymm4, %ymm7, %ymm6     /* ymm6 = mid + 1 */

    /* vblendvpd: dest = mask ? src2 : src1. 
       Mask is sign bit of 64-bit lanes in ymm5.
       We want hi = (mask) ? mid : hi  -> blendvpd(ymm5, ymm4, ymm3) -> ymm3
       We want lo = (mask) ? lo : mid+1 -> blendvpd(ymm5, ymm2, ymm6) -> ymm2
       Instruction: vblendvpd mask, src2, src1, dest
    */
    vblendvpd %ymm5, %ymm4, %ymm3, %ymm3  /* hi = mask ? mid : hi */
    vblendvpd %ymm5, %ymm2, %ymm6, %ymm2  /* lo = mask ? lo : mid+1 */

    jmp .Lvector_binary_search

.Lvector_store_results:
    /* lo (ymm2) holds the result indices */
    vmovdqu %ymm2, (%rbp)

    /* Advance pointers by 4 elements (32 bytes) */
    addq $32, %r15      /* keys += 4 */
    addq $32, %rbp      /* idx += 4 */
    subq $4, %r14       /* q -= 4 */

    cmpq $4, %r14
    jge .Lvector_loop

.Lscalar_loop:
    /* Process remaining queries (0-3) with scalar code */
    testq %r14, %r14
    jz .Lcleanup

.Lscalar_process:
    movq (%r15), %rdi       /* key */
    movq $0, %rax           /* lo = 0 */
    movq %r13, %rbx         /* hi = n */

.Lscalar_binary_search:
    cmpq %rbx, %rax
    jge .Lscalar_store

    leaq (%rax,%rbx), %rcx
    shrq $1, %rcx           /* mid = (lo + hi) / 2 */
    movq (%r12,%rcx,8), %rdx /* sorted[mid] */
    cmpq %rdi, %rdx
    jge .Lscalar_hi         /* sorted[mid] >= key */
    leaq 1(%rcx), %rax      /* lo = mid + 1 */
    jmp .Lscalar_binary_search

.Lscalar_hi:
    movq %rcx, %rbx         /* hi = mid */
    jmp .Lscalar_binary_search

.Lscalar_store:
    movq %rax, (%rbp)       /* store result */

    addq $8, %r15
    addq $8, %rbp
    decq %r14
    jnz .Lscalar_process

.Lcleanup:
    vzeroupper              /* Clean up AVX state */

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
