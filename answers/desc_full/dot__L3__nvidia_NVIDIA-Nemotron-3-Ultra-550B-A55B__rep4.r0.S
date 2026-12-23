.section .text
.globl dot
.type dot, @function
dot:
    # double dot(long n, const double *x, const double *y)
    # rdi = n, rsi = x, rdx = y
    # Return value in xmm0

    vxorpd  %ymm0, %ymm0, %ymm0       # Zero vector accumulator (ymm0)

    movq    %rdi, %rcx                # Copy n to rcx
    shrq    $2, %rcx                  # rcx = n / 4 (number of vector iterations)
    testq   %rcx, %rcx
    jz      .Lscalar_loop             # If n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1             # Load 4 doubles from x (unaligned)
    vfmadd231pd (%rdx), %ymm1, %ymm0  # ymm0 += ymm1 * [y] (FMA)
    addq    $32, %rsi                 # Advance x pointer by 4*8 bytes
    addq    $32, %rdx                 # Advance y pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

    # Horizontal sum of ymm0 (4 doubles) into xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1     # Extract high 128 bits (d2, d3) to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # Add high to low: xmm0 = [d0+d2, d1+d3]
    vmovhlps %xmm0, %xmm1, %xmm1      # Move high 64 bits of xmm0 (d1+d3) to low 64 bits of xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # Add low 64 bits: xmm0[0] = (d0+d2) + (d1+d3)

.Lscalar_loop:
    andq    $3, %rdi                  # rdi = n % 4 (remaining elements)
    testq   %rdi, %rdi
    jz      .Lreturn

.Lscalar_iter:
    vmovsd  (%rsi), %xmm1             # Load x[i]
    vfmadd231sd (%rdx), %xmm1, %xmm0  # xmm0 += xmm1 * y[i] (FMA)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_iter

.Lreturn:
    ret

.size dot, .-dot
