# atax.S - AVX2 implementation of atax (A^T * A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64 ABI, GNU Assembler, AT&T syntax

.section .text
.globl atax
.type atax, @function
.align 32

atax:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # m (outer loop counter)
    movq    %rsi, %r12        # n (constant)
    movq    %rdx, %r13        # A (base pointer)
    movq    %rcx, %r14        # x (base pointer)
    movq    %r8,  %r15        # y (base pointer)
    movq    %r9,  %rbp        # tmp (base pointer)

    # Initialize y[0..n-1] = 0.0 (vectorized)
    vxorpd  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    movq    %r15, %rdi                   # rdi = y pointer
    movq    %r12, %rsi                   # rsi = n
    cmpq    $4, %rsi
    jl      .L_init_y_scalar

.L_init_y_vec:
    vmovupd %ymm0, (%rdi)                # store 4 zeros
    addq    $32, %rdi
    subq    $4, %rsi
    cmpq    $4, %rsi
    jge     .L_init_y_vec

.L_init_y_scalar:
    testq   %rsi, %rsi
    jz      .L_init_y_done
    xorq    %rax, %rax
.L_init_y_scalar_loop:
    movq    %rax, (%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .L_init_y_scalar_loop

.L_init_y_done:
    # Precompute row stride = n * 8
    movq    %r12, %r11
    salq    $3, %r11                     # r11 = n * 8

    # row_ptr = A (start of first row)
    movq    %r13, %r10                   # r10 = current row pointer

    # Outer loop over i = 0..m-1
.L_outer_loop:
    # --- Compute tmp[i] = dot_product(row_i, x) ---
    vxorpd  %ymm1, %ymm1, %ymm1          # ymm1 = accumulator (0)
    movq    %r10, %rdi                   # rdi = row pointer (advances)
    movq    %r14, %rsi                   # rsi = x pointer (advances)

    # Vector loop (4 doubles per iteration)
    movq    %r12, %rdx
    shrq    $2, %rdx                     # rdx = n / 4
    jz      .L_dot_scalar

.L_dot_vec_loop:
    vmovupd (%rdi), %ymm2                # load row segment
    vfmadd231pd (%rsi), %ymm2, %ymm1     # acc += row * x  (FMA)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rdx
    jnz     .L_dot_vec_loop

    # Scalar remainder loop (n % 4 elements)
.L_dot_scalar:
    movq    %r12, %rcx
    andq    $3, %rcx                     # rcx = n % 4
    testq   %rcx, %rcx
    jz      .L_dot_hsum

    vxorpd  %xmm4, %xmm4, %xmm4          # scalar accumulator for remainder
.L_dot_scalar_loop:
    vmovsd  (%rdi), %xmm2                # load row element
    vmulsd  (%rsi), %xmm2, %xmm2         # multiply by x element
    vaddsd  %xmm2, %xmm4, %xmm4          # accumulate in xmm4
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_dot_scalar_loop

    # Horizontal sum of ymm1 (4 doubles) -> xmm1[0]
.L_dot_hsum:
    vextractf128 $1, %ymm1, %xmm2        # high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1          # add high to low
    vhaddpd %xmm1, %xmm1, %xmm1          # horizontal add: xmm1[0] = sum of 4 lanes
    vaddsd  %xmm4, %xmm1, %xmm1          # add scalar remainder

    # Store tmp[i]
    vmovsd  %xmm1, (%rbp)

    # --- Update y: y += row_i * tmp[i] ---
    vbroadcastsd (%rbp), %ymm2           # broadcast tmp[i] to all lanes of ymm2
    movq    %r10, %rdi                   # rdi = row pointer (reset to start of row)
    movq    %r15, %rsi                   # rsi = y pointer

    # Vector loop
    movq    %r12, %rdx
    shrq    $2, %rdx                     # rdx = n / 4
    jz      .L_axpy_scalar

.L_axpy_vec_loop:
    vmovupd (%rsi), %ymm3                # load y segment
    vfmadd231pd (%rdi), %ymm2, %ymm3     # y = tmp[i] * row + y  (FMA)
    vmovupd %ymm3, (%rsi)                # store y segment
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rdx
    jnz     .L_axpy_vec_loop

    # Scalar remainder loop
.L_axpy_scalar:
    movq    %r12, %rcx
    andq    $3, %rcx                     # rcx = n % 4
    testq   %rcx, %rcx
    jz      .L_axpy_done

.L_axpy_scalar_loop:
    vmovsd  (%rdi), %xmm3                # load row element
    vmulsd  %xmm2, %xmm3, %xmm3          # multiply by tmp[i] (in low lane of xmm2)
    vaddsd  (%rsi), %xmm3, %xmm3         # add y element
    vmovsd  %xmm3, (%rsi)                # store y element
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_axpy_scalar_loop

.L_axpy_done:
    # Advance to next row
    addq    %r11, %r10                   # row_ptr += n * 8
    addq    $8, %rbp                     # tmp_ptr += 8
    decq    %rbx
    jnz     .L_outer_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
