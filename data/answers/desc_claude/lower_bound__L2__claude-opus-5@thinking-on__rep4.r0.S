/* call-id: 942458 */
/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }
 *
 * Branchless binary search:
 *
 *     base = 0; len = n;
 *     while (len > 1) {
 *         half = len >> 1;                      // >= 1
 *         if (sorted[base + half - 1] < key)    // conditional move
 *             base += half;
 *         len -= half;
 *     }
 *     result = base + (sorted[base] < key);
 *
 * The number of iterations depends only on n, so 8 independent queries are
 * run in lockstep through two AVX2 gather chains; the remainder (< 8) is
 * handled by a scalar cmov loop.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12

    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    testq   %rdx, %rdx
    jle     .Ldone                  /* q <= 0 : nothing to do          */
    movq    %rdx, %r9               /* r9 = remaining queries          */
    testq   %rdi, %rdi
    jle     .Lzero_n                /* defensive: n <= 0 -> all zeros  */

    cmpq    $8, %r9
    jl      .Lscalar_setup

/* ------------------------------------------------------------------ */
/* vectorized part: 8 queries per iteration                           */
/* ------------------------------------------------------------------ */
.Lvec_loop:
    vmovdqu (%rcx), %ymm0           /* keys  0..3                      */
    vmovdqu 32(%rcx), %ymm1         /* keys  4..7                      */
    vpxor   %xmm2, %xmm2, %xmm2     /* base0 = 0                       */
    vpxor   %xmm3, %xmm3, %xmm3     /* base1 = 0                       */
    movq    %rdi, %r10              /* len = n                         */
    cmpq    $2, %r10
    jl      .Lvec_final

.Lvec_inner:
    movq    %r10, %r11
    shrq    $1, %r11                /* half = len >> 1  (>= 1)         */
    subq    %r11, %r10              /* len -= half                     */

    leaq    -1(%r11), %rax
    vmovq   %rax, %xmm4
    vpbroadcastq %xmm4, %ymm4       /* half - 1                        */
    vmovq   %r11, %xmm5
    vpbroadcastq %xmm5, %ymm5       /* half                            */

    vpaddq  %ymm4, %ymm2, %ymm6     /* probe index set 0               */
    vpaddq  %ymm4, %ymm3, %ymm7     /* probe index set 1               */

    vpcmpeqd %ymm8, %ymm8, %ymm8    /* all-ones gather masks           */
    vpcmpeqd %ymm9, %ymm9, %ymm9
    vpgatherqq %ymm8, (%rsi,%ymm6,8), %ymm10
    vpgatherqq %ymm9, (%rsi,%ymm7,8), %ymm11

    vpcmpgtq %ymm10, %ymm0, %ymm10  /* key > val  ==  val < key        */
    vpcmpgtq %ymm11, %ymm1, %ymm11

    vpand   %ymm5, %ymm10, %ymm10   /* half or 0                       */
    vpand   %ymm5, %ymm11, %ymm11
    vpaddq  %ymm10, %ymm2, %ymm2
    vpaddq  %ymm11, %ymm3, %ymm3

    cmpq    $2, %r10
    jge     .Lvec_inner

.Lvec_final:
    vpcmpeqd %ymm8, %ymm8, %ymm8
    vpcmpeqd %ymm9, %ymm9, %ymm9
    vpgatherqq %ymm8, (%rsi,%ymm2,8), %ymm10
    vpgatherqq %ymm9, (%rsi,%ymm3,8), %ymm11

    vpcmpgtq %ymm10, %ymm0, %ymm10  /* -1 where sorted[base] < key     */
    vpcmpgtq %ymm11, %ymm1, %ymm11
    vpsubq  %ymm10, %ymm2, %ymm2    /* base + 1 where that holds       */
    vpsubq  %ymm11, %ymm3, %ymm3

    vmovdqu %ymm2, (%r8)
    vmovdqu %ymm3, 32(%r8)

    addq    $64, %rcx
    addq    $64, %r8
    subq    $8, %r9
    cmpq    $8, %r9
    jge     .Lvec_loop

/* ------------------------------------------------------------------ */
/* scalar remainder                                                   */
/* ------------------------------------------------------------------ */
.Lscalar_setup:
    testq   %r9, %r9
    jle     .Ldone

.Lscalar_loop:
    movq    (%rcx), %rax            /* key                             */
    xorl    %r12d, %r12d            /* base = 0                        */
    movq    %rdi, %r10              /* len = n                         */
    cmpq    $2, %r10
    jl      .Lscalar_final

.Lscalar_inner:
    movq    %r10, %r11
    shrq    $1, %r11                /* half                            */
    subq    %r11, %r10              /* len -= half                     */
    leaq    -1(%r12,%r11), %rbx     /* base + half - 1                 */
    xorl    %ebp, %ebp
    cmpq    (%rsi,%rbx,8), %rax     /* key  vs  sorted[...]            */
    cmovg   %r11, %rbp              /* key > val ? half : 0            */
    addq    %rbp, %r12
    cmpq    $2, %r10
    jge     .Lscalar_inner

.Lscalar_final:
    xorl    %ebx, %ebx
    cmpq    (%rsi,%r12,8), %rax
    setg    %bl
    addq    %rbx, %r12
    movq    %r12, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    decq    %r9
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* n <= 0 : every answer is 0 */
.Lzero_n:
    xorl    %eax, %eax
.Lzero_n_loop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero_n_loop
    jmp     .Ldone

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
