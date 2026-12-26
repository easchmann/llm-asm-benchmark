/*
 * lower_bound - Vectorized lower_bound search using AVX2
 * 
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * 
 * System V AMD64 ABI:
 *   RDI = n
 *   RSI = sorted
 *   RDX = q
 *   RCX = keys
 *   R8  = idx
 */

.text
.globl lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    /* Prologue: save callee-saved RBX */
    pushq   %rbx

    /* Register setup */
    movq    %rcx, %rbx        /* RBX = keys pointer (current) */
    movq    %r8,  %r9         /* R9  = idx pointer (current) */
    movq    %rdx, %r10        /* R10 = q */
    shrq    $2, %r10          /* R10 = q / 4 (chunk count) */
    movq    %rdx, %rcx        /* RCX = q */
    andq    $3, %rcx          /* RCX = q % 4 (remainder count) */

    /* Broadcast constants */
    movq    $1, %rax
    vpbroadcastq %rax, %ymm7  /* YMM7 = 1 (for mid+1) */
    vpbroadcastq %rdi, %ymm8  /* YMM8 = n (initial hi) */

    /* Vectorized chunk loop: process 4 keys at a time */
    testq   %r10, %r10
    jz      .remainder_loop

.vec_loop:
    /* Load 4 keys from [RBX] */
    vmovdqu (%rbx), %ymm0     /* YMM0 = keys[0..3] */

    /* Initialize lo=0, hi=n */
    vpxor   %ymm1, %ymm1, %ymm1   /* YMM1 = lo = 0 */
    vmovdqa %ymm8, %ymm2          /* YMM2 = hi = n */

.inner_loop:
    /* Prepare gather mask (all ones) in YMM9 */
    vpcmpeqq %ymm9, %ymm9, %ymm9  /* YMM9 = all ones */

    /* mid = lo + (hi - lo) / 2 */
    vpsubq  %ymm1, %ymm2, %ymm3   /* YMM3 = hi - lo */
    vpsrlq  $1, %ymm3, %ymm3      /* YMM3 = (hi - lo) / 2 (unsigned, hi >= lo) */
    vpaddq  %ymm1, %ymm3, %ymm3   /* YMM3 = mid = lo + (hi - lo)/2 */

    /* Gather sorted[mid] using YMM9 as mask */
    vpgatherqq (%rsi, %ymm3, 8), %ymm4, %ymm9   /* YMM4 = sorted[mid] */

    /* Compare: mask = (keys > sorted_mid) i.e. sorted_mid < keys */
    vpcmpgtq %ymm4, %ymm0, %ymm5   /* YMM5 = mask (all 1s where true) */

    /* mid + 1 */
    vpaddq  %ymm7, %ymm3, %ymm6    /* YMM6 = mid + 1 */

    /* lo = blend(mid+1, lo, mask) */
    vpand   %ymm5, %ymm6, %ymm9    /* YMM9 = mask & (mid+1) */
    vpandn  %ymm5, %ymm1, %ymm10   /* YMM10 = ~mask & lo */
    vpor    %ymm9, %ymm10, %ymm1   /* YMM1 = new lo */

    /* hi = blend(mid, hi, mask) -- note: mask true means keep hi, false means mid */
    vpandn  %ymm5, %ymm3, %ymm9    /* YMM9 = ~mask & mid */
    vpand   %ymm5, %ymm2, %ymm10   /* YMM10 = mask & hi */
    vpor    %ymm9, %ymm10, %ymm2   /* YMM2 = new hi */

    /* Loop condition: any(hi > lo) */
    vpcmpgtq %ymm1, %ymm2, %ymm5   /* YMM5 = (hi > lo) */
    vptest  %ymm5, %ymm5
    jnz     .inner_loop

    /* Store results (final lo) to idx */
    vmovdqu %ymm1, (%r9)

    /* Advance pointers */
    addq    $32, %rbx               /* keys += 4 */
    addq    $32, %r9                /* idx  += 4 */

    /* Next chunk */
    decq    %r10
    jnz     .vec_loop

/* Scalar remainder loop: process 1-3 remaining keys */
.remainder_loop:
    testq   %rcx, %rcx
    jz      .done

.scalar_loop:
    /* Load key */
    movq    (%rbx), %r8             /* R8 = key */

    /* Binary search */
    xorq    %rax, %rax              /* RAX = lo = 0 */
    movq    %rdi, %rdx              /* RDX = hi = n */

.scalar_search:
    cmpq    %rdx, %rax
    jge     .scalar_found

    movq    %rdx, %r10
    subq    %rax, %r10
    shrq    $1, %r10
    addq    %rax, %r10              /* R10 = mid */

    movq    (%rsi,%r10,8), %r11     /* R11 = sorted[mid] */
    cmpq    %r8, %r11
    jl      .scalar_less            /* if sorted[mid] < key */

    /* sorted[mid] >= key: hi = mid */
    movq    %r10, %rdx
    jmp     .scalar_search

.scalar_less:
    /* sorted[mid] < key: lo = mid + 1 */
    leaq    1(%r10), %rax
    jmp     .scalar_search

.scalar_found:
    /* Store result */
    movq    %rax, (%r9)

    /* Advance pointers */
    addq    $8, %rbx
    addq    $8, %r9

    decq    %rcx
    jnz     .scalar_loop

.done:
    /* Epilogue */
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
