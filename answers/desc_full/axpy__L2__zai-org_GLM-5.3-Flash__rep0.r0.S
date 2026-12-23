# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i], for i = 0 .. n-1
#
# System V AMD64 ABI:
#   n  -> rdi  (long)
#   a  -> xmm0 (double)
#   x  -> rsi  (const double *)
#   y  -> rdx  (double *)
#
# Uses AVX: 4 doubles per ymm iteration with unaligned loads/stores,
# scalar (SD) handling for the remaining n % 4 elements.

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # xmm0 holds the scalar 'a'; broadcast it to all lanes of ymm0.
    vbroadcastsd %xmm0, %ymm0

   movq    %rdi, %rcx                      # rcx = n
    movq    %rsi, %r8                       # r8 = x pointer
    movq    %rdx, %r9                       # r9 = y pointer

    # Number of full 4-element vector iterations: n >> 2
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    je      .Ltail

.Lvec_loop:
    vmovupd (%r8), %ymm1                    # load 4 doubles from x
    vmulpd  %ymm0, %ymm1, %ymm1             # a * x
    vaddpd  (%r9), %ymm1, %ymm1             # + y (in-memory operand)
    vmovupd %ymm1, (%r9)                    # store back to y
    addq    $32, %r8                        # advance x by 4 doubles
    addq    $32, %r9                        # advance y by 4 doubles
    decq    %rax
    jne     .Lvec_loop

.Ltail:
    # Handle remaining n % 4 elements with scalar instructions.
    movq    %rcx, %rax
    andq    $3, %rax
    je      .Ldone

.Lscalar_loop:
    vmovsd  (%r8), %xmm1                    # load x[i] into low lane
    vmulsd  %xmm0, %xmm1, %xmm1             # a * x[i] (low lane)
    vaddsd  (%r9), %xmm1, %xmm1             # + y[i]
    vmovsd  %xmm1, (%r9)                    # store back to y[i]
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jne     .Lscalar_loop

.Ldone:
    vzeroupper                              # avoid AVX/SSE transition penalty
    ret

    .size axpy, .-axpy
