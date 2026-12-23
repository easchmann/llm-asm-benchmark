.section .rodata
.align 32
.LC0:
    .double 0.33333333333333331  # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into ymm4 (all four lanes)
    vbroadcastsd .LC0(%rip), %ymm4

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # Use caller-saved registers for everything
    movq    %rdi, %r8            # r8 = tsteps (outer loop counter)
    movq    %rsi, %r9            # r9 = n
    # rdx = A, rcx = B (preserved)

    # Compute n_minus_2 = n - 2, vec_count = (n-2)/4, rem = (n-2)%4
    leaq    -2(%r9), %r10        # r10 = n_minus_2
    movq    %r10, %r11
    shrq    $2, %r11             # r11 = vec_count
    movq    %r10, %rdi
    andq    $3, %rdi             # rdi = rem

.Louter:
    # ---------- B update: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    # Vectorized part
    testq   %r11, %r11
    jz      .Lb_scalar
    movq    %r11, %rax           # rax = vec_count loop counter
    xorq    %rsi, %rsi           # rsi = byte offset (0, 32, 64, ...)
.Lb_vec:
    vmovupd (%rdx,%rsi), %ymm0           # A[i-1 .. i+2]
    vmovupd 8(%rdx,%rsi), %ymm1          # A[i .. i+3]
    vmovupd 16(%rdx,%rsi), %ymm2         # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0          # multiply by 1/3
    vmovupd %ymm0, 8(%rcx,%rsi)          # store to B[i .. i+3]
    addq    $32, %rsi
    decq    %rax
    jnz     .Lb_vec

    # Scalar remainder for B update
.Lb_scalar:
    testq   %rdi, %rdi
    jz      .La_vec
    leaq    (%rdx,%rsi), %r10            # r10 = &A[i-1] for first scalar
    leaq    8(%rcx,%rsi), %r11           # r11 = &B[i] for first scalar
    movq    %rdi, %rax                   # rax = rem counter
.Lb_scalar_loop:
    vmovsd  (%r10), %xmm0
    vmovsd  8(%r10), %xmm1
    vmovsd  16(%r10), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lb_scalar_loop

    # ---------- A update: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
    # Recompute vec_count and reset offset
    leaq    -2(%r9), %r10                # r10 = n_minus_2
    movq    %r10, %r11
    shrq    $2, %r11                     # r11 = vec_count
    # rem is still in %rdi

    # Vectorized part
    testq   %r11, %r11
    jz      .La_scalar
    movq    %r11, %rax
    xorq    %rsi, %rsi
.La_vec:
    vmovupd (%rcx,%rsi), %ymm0           # B[i-1 .. i+2]
    vmovupd 8(%rcx,%rsi), %ymm1          # B[i .. i+3]
    vmovupd 16(%rcx,%rsi), %ymm2         # B[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%rsi)          # store to A[i .. i+3]
    addq    $32, %rsi
    decq    %rax
    jnz     .La_vec

    # Scalar remainder for A update
.La_scalar:
    testq   %rdi, %rdi
    jz      .Louter_end
    leaq    (%rcx,%rsi), %r10            # r10 = &B[i-1] for first scalar
    leaq    8(%rdx,%rsi), %r11           # r11 = &A[i] for first scalar
    movq    %rdi, %rax
.La_scalar_loop:
    vmovsd  (%r10), %xmm0
    vmovsd  8(%r10), %xmm1
    vmovsd  16(%r10), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .La_scalar_loop

.Louter_end:
    decq    %r8
    jnz     .Louter

    ret
.size jacobi1d, .-jacobi1d
