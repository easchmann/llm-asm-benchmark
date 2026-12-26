/*
 * trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j]   for i = 0 .. n-1
 *
 * L is an n x n matrix, row-major; only the lower triangle (j <= i) is
 * referenced, the entries above the diagonal are never loaded.
 * x and y do not overlap with L or each other, n >= 1.
 *
 * System V AMD64 ABI: n=%rdi, L=%rsi, x=%rdx, y=%rcx
 * Uses AVX2 256-bit packed doubles (no AVX-512, no calls).
 */

    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    pushq   %rbx                    /* keep the callee-saved register   */
    mov     %rdx, %rbx              /* %rbx = x base (constant)         */
    mov     %rdi, %r11
    shl     $3, %r11                /* %r11 = 8*n = distance of one row */
    mov     $1, %r8                 /* %r8 = m = i+1 = row length       */

.Lrow_loop:
    mov     %rsi, %rax              /* %rax = pointer into the row of L */
    mov     %rbx, %r9               /* %r9  = pointer into x            */
    mov     %r8, %r10
    shr     $2, %r10                /* full 4-element chunks            */
    mov     %r8, %rdx
    and     $3, %rdx                /* scalar tail count (0..3)         */
    test    %r10, %r10
    jz      .Lscalar_only           /* m < 4: plain scalar accumulation */

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmp     $4, %r10
    jb      .Lvec_chunks            /* fewer than 16 elements           */

    .p2align 4
.Lvec_main:                         /* 4 chunks of 4 doubles = 16 elems */
    vmovupd (%rax), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rax), %ymm4
    vmovupd 32(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rax), %ymm4
    vmovupd 64(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rax), %ymm4
    vmovupd 96(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add     $128, %rax
    add     $128, %r9
    sub     $4, %r10
    cmp     $4, %r10
    jae     .Lvec_main

.Lvec_chunks:                       /* remaining chunks of 4 elements   */
    test    %r10, %r10
    jz      .Lreduce
.Lvec_chunks_loop:
    vmovupd (%rax), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %rax
    add     $32, %r9
    dec     %r10
    jnz     .Lvec_chunks_loop

.Lreduce:                           /* horizontal sum of the accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lscalar_tail

.Lscalar_only:                      /* whole row has fewer than 4 elems */
    vxorpd  %xmm0, %xmm0, %xmm0

.Lscalar_tail:                      /* 0..3 trailing elements           */
    test    %rdx, %rdx
    jz      .Lrow_end
.Lscalar_loop:
    vmovsd  (%rax), %xmm1
    vmulsd  (%r9), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rax
    add     $8, %r9
    dec     %rdx
    jnz     .Lscalar_loop

.Lrow_end:
    vmovsd  %xmm0, -8(%rcx, %r8, 8) /* y[i] = y[m-1]                    */
    add     %r11, %rsi              /* next row of L                    */
    inc     %r8                     /* next row length m = i+1          */
    cmp     %rdi, %r8
    jbe     .Lrow_loop

    vzeroupper
    popq    %rbx
    ret

    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
