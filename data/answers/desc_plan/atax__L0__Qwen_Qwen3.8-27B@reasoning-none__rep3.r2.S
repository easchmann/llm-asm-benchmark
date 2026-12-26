    .text
    .globl atax
    .p2align 4
    .type atax, @function
atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    pushq   %r11

    # Argument mapping (System V AMD64 ABI):
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = x
    # %r8  = y
    # %r9  = tmp

    # Save arguments to stable registers
    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = x
    movq    %r8,  %rbx        # rbx = y
    movq    %r9,  %r11        # r11 = tmp

    # ------------------------------------------------------------------
    # Step 1: Initialize y[0..n-1] to 0.0
    # ------------------------------------------------------------------
    leaq    (%rbx), %r8       # r8 = current pointer to y
    movq    %r13, %rcx        # rcx = n (remaining elements to zero)

    # Create zero vector
    vpxorq  %ymm0, %ymm0, %ymm0

    # Vector zero loop (4 doubles at a time)
    cmpq    $4, %rcx
    jl      .Lzero_y_scalar_start

.Lzero_y_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lzero_y_vec

.Lzero_y_scalar_start:
    # Scalar zero for remaining elements
    cmpq    $0, %rcx
    je      .Lzero_y_done
.Lzero_y_scalar:
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %rcx
    jne     .Lzero_y_scalar
.Lzero_y_done:

    # ------------------------------------------------------------------
    # Step 2: Outer loop over rows i = 0..m-1
    # ------------------------------------------------------------------
    xorq    %rax, %rax        # rax = i = 0
    cmpq    $0, %r12
    je      .Lepilogue        # m == 0 (should not happen per spec, but safe)

.Louter_loop:
    # Compute base address of row i: A + i * n
    # rax = i, r13 = n
    movq    %rax, %rdx        # temp copy for multiplication
    imulq   %r13, %rdx        # rdx = i * n (element offset)
    leaq    (%r14, %rdx, 8), %r8   # r8 = pointer to A[i*n] (start of row)
    leaq    (%r11, %rdx, 8), %r9   # r9 = pointer to tmp[i]

    # ------------------------------------------------------------------
    # Inner Loop 1: Compute dot product tmp[i] = sum(A[i][j] * x[j])
    # ------------------------------------------------------------------
    vpxorq  %ymm0, %ymm0, %ymm0   # ymm0 = accumulator (zero)
    leaq    (%r15), %rcx          # rcx = pointer to x
    movq    %r13, %r10            # r10 = n (loop counter)

    # Vector dot product loop
    cmpq    $4, %r10
    jl      .Ldot_scalar_start

.Ldot_vec:
    vmovupd (%r8), %ymm1          # load A[i][j..j+3]
    vmovupd (%rcx), %ymm2         # load x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %rcx
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .Ldot_vec

.Ldot_scalar_start:
    # Scalar dot product for remaining elements
    cmpq    $0, %r10
    je      .Ldot_done
.Ldot_scalar:
    vmovsd  (%r8), %xmm1
    vmovsd  (%rcx), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %ymm0, %ymm0
    addq    $8, %r8
    addq    $8, %rcx
    decq    %r10
    jne     .Ldot_scalar
.Ldot_done:

    # Horizontal sum of ymm0 to get scalar result
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = [s0+s2, s1+s3]
    # Now sum the two lanes in xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm1 # swap: [s1+s3, s0+s2, s1+s3, s0+s2]
    vaddpd  %xmm1, %xmm1, %xmm1     # [s0+s1+s2+s3, ...]
    # Now xmm1 lane 0 has the sum.

    # Store to tmp[i]
    movsd   %xmm1, (%r9)

    # ------------------------------------------------------------------
    # Inner Loop 2: Update y[j] += A[i][j] * tmp[i]
    # ------------------------------------------------------------------
    # Load scalar tmp[i]
    movsd   (%r9), %xmm0
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    # Reset pointers
    # Recompute: r8 = A + i*n
    # We have rax = i from the outer loop
    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%r14, %rdx, 8), %r8   # r8 = pointer to A[i*n]

    # Reset counter
    movq    %r13, %r10            # r10 = n

    # Vector update loop
    cmpq    $4, %r10
    jl      .Lupdate_y_scalar_start

.Lupdate_y_vec:
    vmovupd (%r8), %ymm2          # load A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2   # A * tmp[i]
    vmovupd (%rbx), %ymm3         # load y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3   # y += A*tmp[i]
    vmovupd %ymm3, (%rbx)         # store y
    addq    $32, %r8
    addq    $32, %rbx
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .Lupdate_y_vec

.Lupdate_y_scalar_start:
    # Scalar update for remaining elements
    cmpq    $0, %r10
    je      .Lupdate_y_done
.Lupdate_y_scalar:
    vmovsd  (%r8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2   # A * tmp[i] (xmm1 has broadcasted scalar)
    vmovsd  (%rbx), %xmm3
    vaddpd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx)
    addq    $8, %r8
    addq    $8, %rbx
    decq    %r10
    jne     .Lupdate_y_scalar
.Lupdate_y_done:

    # Advance outer loop
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter_loop

.Lepilogue:
    vzeroupper
    popq    %r11
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
