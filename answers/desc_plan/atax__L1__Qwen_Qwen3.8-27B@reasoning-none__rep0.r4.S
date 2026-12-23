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

    # Precompute n * 8 for row stride (not strictly needed, computed each iteration)

    # Outer loop: i = 0 to m-1
    xorq    %rax, %rax    # rax = i

.Louter:
    # Compute A row base: A + i * n * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx    # rcx = i * n
    shlq    $3, %rcx      # rcx = i * n * 8
    leaq    (%r14, %rcx), %r9   # r9 = &A[i][0]

    # --- Pass 1: dot product ---
    vpxor   %xmm1, %xmm1, %xmm1  # scalar accumulator (also used as temp)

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

    # Reduce ymm0 to scalar
    # ymm0 = [a,b,c,d,e,f,g,h]
    # vhaddpd ymm0,ymm0 -> [a+b, c+d, e+f, g+h, a+b, c+d, e+f, g+h]
    vhaddpd %ymm0, %ymm0, %ymm1
    # vhaddpd again -> [(a+b+c+d), (e+f+g+h), (a+b+c+d), (e+f+g+h)]
    vhaddpd %ymm1, %ymm1, %ymm1
    # Extract lower 128 bits: xmm2 = [(sum1), (sum2), ...]
    vextractf128 $0, %ymm1, %xmm2
    # xmm2 = [s1, s2, s1, s2] where s1=sum of first 4, s2=sum of last 4
    # We want s1 + s2
    # Use shufpd to swap: shufpd $1, xmm2, xmm2 -> [s2, s1, s2, s1]
    vshufpd  $1, %xmm2, %xmm2, %xmm3
    vaddpd   %xmm3, %xmm2, %xmm2
    # Now xmm2 lane 0 has s1+s2
    # Add to scalar accumulator xmm1? No, xmm1 is currently the reduced vector.
    # Let's put the result in xmm1 for the tail.
    vmovsd  0(%xmm2), %xmm1  # Extract lowest double to xmm1

.Ldot_tail:
    # Scalar remainder
    # r9 is at the start of the tail (after n/8 * 64 bytes)
    # r8 is at the start of the tail for x
    movq    %r13, %rcx
    andq    $7, %rcx
    test    %rcx, %rcx
    je      .Ldot_done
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
    movsd   %xmm1, 0(%r10, %rax, 8)

    # --- Pass 2: y[j] += A[i][j] * tmp[i] ---
    # Load tmp[i] into xmm1
    movsd   0(%r10, %rax, 8), %xmm1

    # Reset r9 to row base for A
    movq    %r13, %rcx
    imulq   %rax, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx), %r9

    movq    %r13, %rcx
    shrq    $3, %rcx      # rcx = n / 8
    test    %rcx, %rcx
    je      .Ly_tail

    # Prepare broadcast of xmm1 to ymm3
    # We want ymm3 = [x, x, x, x, x, x, x, x] where x is the scalar in xmm1 lane 0.
    # Method:
    # 1. vmovsd %xmm1, %ymm3  (only loads 8 bytes, upper is undefined) - Bad idea if we use unaligned load?
    #    Actually, vmovsd ymm, xmm only affects the low 64 bits of the ymm, rest is undefined.
    #    But we can use vinsertf128 or vshufpd.
    # Let's use:
    #   vmovddup %xmm1, %ymm3  -> This duplicates the lower 64 bits to all 4 lanes?
    #   According to Intel docs: vmovddup ymm, xmm duplicates the lower 64-bit element.
    #   So ymm3 will be [x, x, x, x, x, x, x, x]. This is perfect.
    vmovddup %xmm1, %ymm3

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
