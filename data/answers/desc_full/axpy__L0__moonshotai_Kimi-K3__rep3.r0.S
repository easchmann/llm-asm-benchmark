/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * System V AMD64 calling convention:
 *   rdi  = n          (>= 1)
 *   xmm0 = a
 *   rsi  = x          (does not overlap y)
 *   rdx  = y          (input/output)
 *
 * Uses: AVX2 4-wide vector loop + SSE2 scalar tail.
 * Clobbers only caller-saved registers (rax, rcx, xmm/ymm0-2).
 */

    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    vbroadcastsd    %xmm0, %ymm1        # ymm1 = { a, a, a, a }

    movq            %rdi, %rax
    andq            $-4, %rax           # rax = n rounded down to a multiple of 4
    xorl            %ecx, %ecx          # i = 0

    cmpq            %rax, %rcx
    jae             .Ltail              # fewer than 4 elements total

    .p2align 4
.Lloop4:                                # main loop: 4 doubles per iteration
    vmovupd         (%rsi,%rcx,8), %ymm2    # ymm2 = x[i..i+3]
    vmulpd          %ymm1, %ymm2, %ymm2     # ymm2 = a * x[i..i+3]
    vaddpd          (%rdx,%rcx,8), %ymm2, %ymm2 # ymm2 += y[i..i+3]
    vmovupd         %ymm2, (%rdx,%rcx,8)    # store y[i..i+3]
    addq            $4, %rcx
    cmpq            %rax, %rcx
    jb              .Lloop4

.Ltail:
    vzeroupper                          # safe before scalar SSE code
    cmpq            %rdi, %rcx
    jae             .Ldone              # no remainder

    .p2align 4
.Lloop1:                                # scalar remainder loop (0..3 iterations)
    movsd           (%rsi,%rcx,8), %xmm2
    mulsd           %xmm0, %xmm2
    addsd           (%rdx,%rcx,8), %xmm2
    movsd           %xmm2, (%rdx,%rcx,8)
    incq            %rcx
    cmpq            %rdi, %rcx
    jb              .Lloop1

.Ldone:
    ret

    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
