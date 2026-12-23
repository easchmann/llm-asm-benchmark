/* void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 *   y   -> %rdx
 *
 * Computes: y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 * Uses a 4-wide AVX main loop and a scalar tail.
 * NOTE: only AVX instructions are used (register-source vbroadcastsd is
 * AVX2-only, so the broadcast of 'a' is done with vmovddup + vinsertf128).
 */
    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    /* Broadcast a into all four lanes of ymm0 (AVX-only).
     * After this, lane 0 of xmm0 still holds the scalar value a. */
    vmovddup        %xmm0, %xmm0                # xmm0 = [a, a]
    vinsertf128     $1, %xmm0, %ymm0, %ymm0     # ymm0 = [a, a, a, a]

    xorq            %rax, %rax                  # i = 0
    movq            %rdi, %rcx
    andq            $-4, %rcx                   # rcx = n rounded down to a multiple of 4

    cmpq            %rcx, %rax
    jae             .Ltail_check                # n < 4 -> straight to the tail

    .p2align 4
.Lvec_loop:
    vmovupd         (%rsi,%rax,8), %ymm1        # load x[i..i+3]
    vmulpd          %ymm0, %ymm1, %ymm1         # a * x[i..i+3]
    vaddpd          (%rdx,%rax,8), %ymm1, %ymm1 # + y[i..i+3]
    vmovupd         %ymm1, (%rdx,%rax,8)        # store y[i..i+3]
    addq            $4, %rax
    cmpq            %rcx, %rax
    jb              .Lvec_loop

.Ltail_check:
    cmpq            %rdi, %rax                  # any remaining elements (0..3)?
    jae             .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd          (%rsi,%rax,8), %xmm1        # load x[i]
    vmulsd          %xmm0, %xmm1, %xmm1         # a * x[i]
    vaddsd          (%rdx,%rax,8), %xmm1, %xmm1 # + y[i]
    vmovsd          %xmm1, (%rdx,%rax,8)        # store y[i]
    incq            %rax
    cmpq            %rdi, %rax
    jb              .Lscalar_loop

.Ldone:
    vzeroupper                                  # avoid AVX/SSE transition penalty
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
