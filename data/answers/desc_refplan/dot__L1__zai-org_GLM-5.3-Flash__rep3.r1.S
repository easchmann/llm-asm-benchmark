/* double dot(long n, const double *x, const double *y) */
/* System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0 */

    .text
    .globl dot
dot:
    /* rax = n & -4 (largest multiple of 4 <= n) */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* clear 4-lane vector accumulator */
    vpxor   %ymm0, %ymm0, %ymm0

    /* rcx = element index i */
    xorq    %rcx, %rcx

.Lvec_loop:
    cmpq    %rax, %rcx          /* i >= n&-4 ? */
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1     /* x[i..i+3] */
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lreduce:
    /* fold upper 128 bits into lower 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    /* horizontal add: low lane = sum of both doubles */
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    /* remaining n mod 4 elements, resuming at index rcx */
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
