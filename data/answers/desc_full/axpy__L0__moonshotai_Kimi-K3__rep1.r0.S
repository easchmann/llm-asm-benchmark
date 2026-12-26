/* void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 *   y   -> %rdx
 *
 * Computes: y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 * Uses AVX2 for the 4-wide main loop, scalar AVX/SSE for the tail.
 */
    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    vbroadcastsd    %ymm0, %ymm0        # ymm0 = [a, a, a, a]; xmm0 still = a

    xorq            %rax, %rax          # i = 0
    movq            %rdi, %rcx
    andq            $-4, %rcx           # rcx = n rounded down to multiple of 4

    cmpq            %rcx, %rax
    jae             .Ltail_check        # fewer than 4 elements -> scalar path

    .p2align 4
.Lvec_loop:
    vmovupd         (%rsi,%rax,8), %ymm1    # load x[i..i+3]
    vmulpd          %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
    vaddpd          (%rdx,%rax,8), %ymm1, %ymm1 # + y[i..i+3]
    vmovupd         %ymm1, (%rdx,%rax,8)    # store y[i..i+3]
    addq            $4, %rax
    cmpq            %rcx, %rax
    jb              .Lvec_loop

.Ltail_check:
    cmpq            %rdi, %rax          # any remaining elements (0..3)?
    jae             .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd          (%rsi,%rax,8), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1     # a * x[i]
    vaddsd          (%rdx,%rax,8), %xmm1, %xmm1 # + y[i]
    vmovsd          %xmm1, (%rdx,%rax,8)
    incq            %rax
    cmpq            %rdi, %rax
    jb              .Lscalar_loop

.Ldone:
    vzeroupper                          # avoid AVX/SSE transition penalty
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
