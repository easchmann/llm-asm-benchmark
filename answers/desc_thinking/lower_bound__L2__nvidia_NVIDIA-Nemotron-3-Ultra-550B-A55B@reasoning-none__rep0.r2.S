.section .text
.balign 16
.global lower_bound
.type lower_bound, @function
lower_bound:
    /* Arguments:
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

    /* Pre-load constant 1 vector */
    vpcmpeqb %ymm12, %ymm12, %ymm12
    vpsrlq $63, %ymm12, %ymm12       /* ymm12 = 1 in each lane */

.Lvector_loop:
    /* Load 4 keys using 256-bit load */
    vmovdqu (%r15), %ymm0

    /* Broadcast n to all 4 lanes */
    vmovq %r13, %xmm1
    vpbroadcastq %xmm1, %ymm1

    /* Initialize lo = 0, hi = n */
    vpxor %ymm2, %ymm2, %ymm2        /* lo = 0 */
    vmovdqa %ymm1, %ymm3             /* hi = n */

.Lvector_binary_search:
    /* mid = (lo + hi) >> 1 */
    vpaddq %ymm2, %ymm3, %ymm4
    vpsrlq $1, %ymm4, %ymm4          /* mid */

    /* Check if lo >= hi (termination condition) */
    vpcmpgtq %ymm3, %ymm2, %ymm5     /* lo > hi */
    vpcmpeqq %ymm2, %ymm3, %ymm6     /* lo == hi */
    vpor %ymm5, %ymm6, %ymm5         /* lo >= hi */
    vmovmskps %ymm5, %eax
    testl %eax, %eax
    jnz .Lvector_store_results

    /* Load sorted[mid] for each lane - extract addresses and scalar load */
    vmovdqa %ymm4, %ymm8             /* copy mid */
    vpsllq $3, %ymm8, %ymm8          /* mid * 8 */
    vpbroadcastq %r12, %ymm7         /* broadcast sorted base */
    vpaddq %ymm7, %ymm8, %ymm8       /* sorted + mid*8 */

    /* Extract 4 addresses and load values */
    vmovq %xmm8, %rax                /* lane 0 */
    vpextrq $1, %xmm8, %rbx          /* lane 1 */
    vpextrq $2, %xmm8, %rcx          /* lane 2 */
    vpextrq $3, %xmm8, %rdx          /* lane 3 */
    movq (%rax), %rax
    movq (%rbx), %rbx
    movq (%rcx), %rcx
    movq (%rdx), %rdx

    /* Pack back into vector */
    vmovq %rax, %xmm8
    vpinsrq $1, %rbx, %xmm8, %xmm8
    vpinsrq $2, %rcx, %xmm8, %xmm8
    vpinsrq $3, %rdx, %xmm8, %xmm8

    /* Compare sorted[mid] >= key */
    vpcmpgtq %ymm0, %ymm8, %ymm9     /* sorted[mid] > key */
    vpcmpeqq %ymm0, %ymm8, %ymm10    /* sorted[mid] == key */
    vpor %ymm9, %ymm10, %ymm9        /* sorted[mid] >= key */

    /* If sorted[mid] >= key: hi = mid, else: lo = mid + 1 */
    vmovdqa %ymm4, %ymm11            /* mid */
    vpaddq %ymm4, %ymm12, %ymm11     /* mid + 1 */
    vblendvps %ymm9, %ymm11, %ymm4, %ymm3  /* hi = blend(hi, mid, mask) */
    vblendvps %ymm9, %ymm11, %ymm2, %ymm2  /* lo = blend(lo, mid+1, ~mask) */

    jmp .Lvector_binary_search

.Lvector_store_results:
    /* Store lo (which equals hi) to idx */
    vmovdqu %ymm2, (%rbp)

    /* Advance pointers by 4 */
    addq $32, %r15      /* keys += 4 */
    addq $32, %rbp      /* idx += 4 */
    subq $4, %r14       /* q -= 4 */

    cmpq $4, %r14
    jge .Lvector_loop

.Lscalar_loop:
    /* Process remaining queries (0-3) with scalar code */
    testq %r14, %r14
    jz .Ldone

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
