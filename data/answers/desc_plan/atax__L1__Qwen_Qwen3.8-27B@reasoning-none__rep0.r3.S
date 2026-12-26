# atax - A^T x multiplication
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64 ABI:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12    # r12 = m
    movq    %rsi, %r13    # r13 = n
    movq    %rdx, %r14    # r14 = A
    movq    %rcx, %r15    # r15 = x
    movq    %r8,  %rbx    # rbx = y
    movq    %r9,  %r10    # r10 = tmp

    # Zero out y[0..n-1]
    vpxor   %xmm0, %xmm0, %xmm0
    leaq    (%rbx), %r11
    movq    %r13, %rax
    shrq    $3, %rax      # rax = n / 8
    test    %rax, %rax
    je      .Lzero_tail
.Lzero_vec:
    vmovupd %xmm0, 0(%r11)
    addq    $8, %r11
    decq    %rax
    jne     .Lzero_vec
.Lzero_tail:
    movq    %r13, %rax
    andq    $7, %rax
    test    %rax, %rax
    je      .Lzero_done
.Lzero_scalar:
    vmovupd %xmm0, 0(%r11)
    addq    $8, %r11
    decq    %rax
    jne     .Lzero_scalar
.Lzero_done:

    # Precompute n * 8 for row stride
    movq    %r13, %r11
    shlq    $3, %r11      # r11 = n * 8 (bytes per row)

    # Outer loop: i = 0 to m-1
    xorq    %rax, %rax    # rax = i

.Louter:
    # Compute A row base: A + i * n * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx    # rcx = i * n
    shlq    $3, %rcx      # rcx = i * n * 8
    leaq    (%r14, %rcx), %r9   # r9 = &A[i][0]

    # --- Pass 1: dot product ---
    vpxor   %xmm1, %xmm1, %xmm1  # scalar accumulator

    # Vector part of dot product
    movq    %r13, %rcx
    shrq    $3, %rcx      # rcx = n / 8
    test    %rcx, %rcx
    je      .Ldot_tail

    vpxor   %ymm0, %ymm0, %ymm0  # vector accumulator
    leaq    (%r15), %r8   # r8 = x pointer

.Ldot_vec:
    vmovupd 0(%r9), %ymm2
    vmovupd 0(%r8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $64, %r9
    addq    $64, %r8
    decq    %rcx
    jne     .Ldot_vec

    # Reduce ymm0 to scalar and add to xmm1
    vhaddpd %ymm0, %ymm0, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $0, %ymm1, %xmm2
    vshufpd  $1, %xmm2, %xmm2, %xmm3
    vaddpd   %xmm3, %xmm2, %xmm2
    # xmm2[0] contains the sum of all 8 lanes
    vaddsd   %xmm2, %xmm1, %xmm1

.Ldot_tail:
    # Scalar remainder
    movq    %r13, %rcx
    andq    $7, %rcx
    test    %rcx, %rcx
    je      .Ldot_done
    # r9 has been advanced by (n/8)*64, which is the start of the tail
.Ldot_scalar:
    movsd   0(%r9), %xmm2
    movsd   0(%r8), %xmm3
    vmulpd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %r9
    addq    $8, %r8
    decq    %rcx
    jne     .Ldot_scalar
.Ldot_done:

    # Store tmp[i] = xmm1
    movsd   %xmm1, (%r10, %rax, 8)

    # --- Pass 2: y[j] += A[i][j] * tmp[i] ---
    # Load tmp[i] into a scalar
    movsd   (%r10, %rax, 8), %xmm1

    # Vector part
    # Reset r9 to row base for A
    movq    %r13, %rcx
    imulq   %rax, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx), %r9

    movq    %r13, %rcx
    shrq    $3, %rcx      # rcx = n / 8
    test    %rcx, %rcx
    je      .Ly_tail

    # Broadcast xmm1 to ymm3
    # Use vinsertf128 to duplicate the lower 128 bits to upper 128 bits
    # First, ensure xmm1 is in a register. We have it in xmm1.
    # vinsertf128 $1, src2, xmm1, %ymm3 -> ymm3 = [upper of src2, lower of src2]
    # We want ymm3 = [lower of xmm1, lower of xmm1]
    # So: vinsertf128 $1, %xmm1, %xmm1, %ymm3? No, AT&T syntax: vinsertf128 imm, src2, xmm, ymm
    # Actually, we can use:
    #   vmovdqa %xmm1, %ymm3  (but this only loads lower 128, upper undefined)
    #   Then vinsertf128 $1, %xmm1, %ymm3, %ymm3
    # Let's do:
    vmovdqa %xmm1, %ymm3
    vinsertf128 $1, %xmm1, %ymm3, %ymm3

    leaq    (%rbx), %r8   # r8 = y pointer

.Ly_vec:
    vmovupd 0(%r8), %ymm0
    vmovupd 0(%r9), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r8)
    addq    $64, %r8
    addq    $64, %r9
    decq    %rcx
    jne     .Ly_vec

.Ly_tail:
    # Scalar remainder
    movq    %r13, %rcx
    andq    $7, %rcx
    test    %rcx, %rcx
    je      .Ly_done
.Ly_scalar:
    movsd   0(%r8), %xmm0
    movsd   0(%r9), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    movsd   %xmm0, 0(%r8)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jne     .Ly_scalar
.Ly_done:

    # Next row
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
