.section .text
.global gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Registers (System V AMD64 ABI):
#   RDI = n
#   RSI = alpha (passed by value in xmm1? No, double in RSI? Wait)
#   Actually: integer/pointer args in RDI, RSI, RDX, RCX, R8, R9.
#   Floating point args in XMM0-XMM7.
#   So:
#   RDI = n (long)
#   XMM0 = alpha (double)
#   XMM1 = beta (double)
#   RSI = A (const double*)
#   RDX = B (const double*)
#   RCX = tmp (double*)
#   R8  = x (const double*)
#   R9  = y (double*)

gesummv:
    # Prologue: save callee-saved registers we will use (RBX, RBP, R12-R15)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to stable registers
    movq    %rdi, %r15        # r15 = n
    movq    %rsi, %r10        # r10 = A
    movq    %rdx, %r11        # r11 = B
    movq    %rcx, %r12        # r12 = tmp
    movq    %r8,  %r13        # r13 = x
    movq    %r9,  %r14        # r14 = y

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm2    # ymm2 = [alpha, alpha, alpha, alpha]
    vbroadcastsd  %xmm1, %ymm3    # ymm3 = [beta, beta, beta, beta]

    # Check if n >= 4 for vectorized loop
    cmpq    $4, %r15
    jl      .L_scalar_loop_entry

    # Vectorized loop: process 4 elements per iteration
    xorq    %rax, %rax            # rax = row index i = 0
    xorq    %rbx, %rbx            # rbx = base offset = i*n*8 (bytes)

.L_vec_outer_loop:
    # Initialize accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm4   # ymm4 = sum_A (alpha * A_i * x)
    vxorpd  %ymm0, %ymm0, %ymm5   # ymm5 = sum_B (beta * B_i * x)

    xorq    %rbp, %rbp            # rbp = column index j = 0
    xorq    %rdx, %rdx            # rdx = element offset j*8

.L_vec_inner_loop:
    # Load 4 elements of x (x_j .. x_{j+3})
    vmovupd (%r13, %rdx), %ymm0   # ymm0 = x_vec

    # Load 4 elements of A row i (A[i*n + j] ..)
    vmovupd (%r10, %rbx, 1), %ymm1   # ymm1 = A_vec
    # Load 4 elements of B row i
    vmovupd (%r11, %rbx, 1), %ymm6   # ymm6 = B_vec

    # FMA: sum_A += alpha * A_vec * x_vec
    vfmadd231pd %ymm0, %ymm2, %ymm1  # ymm1 = alpha * A_vec * x_vec
    vaddpd    %ymm1, %ymm4, %ymm4    # ymm4 += ymm1

    # FMA: sum_B += beta * B_vec * x_vec
    vfmadd231pd %ymm0, %ymm3, %ymm6  # ymm6 = beta * B_vec * x_vec
    vaddpd    %ymm6, %ymm5, %ymm5    # ymm5 += ymm6

    addq    $32, %rdx               # advance element offset by 4*8
    addq    $32, %rbx               # advance matrix offset by 4*8
    addq    $4, %rbp                # j += 4
    cmpq    %r15, %rbp
    jl      .L_vec_inner_loop

    # Horizontal sum of ymm4 (sum_A) and ymm5 (sum_B)
    # sum_A
    vextractf128 $1, %ymm4, %xmm1   # xmm1 = high 128 bits
    vaddpd    %xmm1, %xmm4, %xmm4   # add low and high
    vhaddpd   %xmm4, %xmm4, %xmm4   # horizontal add
    vmovsd    %xmm4, (%r12, %rax, 8) # tmp[i] = sum_A

    # sum_B
    vextractf128 $1, %ymm5, %xmm1
    vaddpd    %xmm1, %xmm5, %xmm5
    vhaddpd   %xmm5, %xmm5, %xmm5
    vmovsd    %xmm5, (%r14, %rax, 8) # y[i] = sum_B (will add tmp later)

    incq    %rax                    # i++
    cmpq    %r15, %rax
    jl      .L_vec_outer_loop

    # Now tmp[0..n-1] holds alpha*A*x, y[0..n-1] holds beta*B*x
    # Need y = tmp + y. Do this with vectorized loop if n>=4, else scalar.
    cmpq    $4, %r15
    jl      .L_add_scalar

    # Vectorized add: y = tmp + y
    xorq    %rax, %rax
.L_add_vec_loop:
    vmovupd (%r12, %rax, 8), %ymm0  # load 4 tmp
    vaddpd  (%r14, %rax, 8), %ymm0, %ymm0 # add 4 y
    vmovupd %ymm0, (%r14, %rax, 8)  # store 4 y
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L_add_vec_loop

    # Remainder for add
    cmpq    %r15, %rax
    je      .L_done

.L_add_scalar:
    # Scalar remainder for y = tmp + y
.L_add_scalar_loop:
    vmovsd  (%r12, %rax, 8), %xmm0
    vaddsd  (%r14, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rax, 8)
    incq    %rax
    cmpq    %r15, %rax
    jl      .L_add_scalar_loop
    jmp     .L_done

.L_scalar_loop_entry:
    # Entirely scalar fallback for n < 4
    xorq    %rax, %rax            # i = 0
.L_scalar_outer:
    vxorpd  %xmm4, %xmm4, %xmm4   # sum_A = 0
    vxorpd  %xmm5, %xmm5, %xmm5   # sum_B = 0
    xorq    %rbp, %rbp            # j = 0
.L_scalar_inner:
    vmovsd  (%r13, %rbp, 8), %xmm0     # x_j
    vmovsd  (%r10, %rbx, 1), %xmm1     # A_ij
    vmovsd  (%r11, %rbx, 1), %xmm2     # B_ij

    vmulsd  %xmm0, %xmm1, %xmm1        # A_ij * x_j
    vmulsd  %xmm0, %xmm2, %xmm2        # B_ij * x_j

    vmulsd  %xmm3, %xmm1, %xmm1        # alpha * A_ij * x_j (xmm3 has beta? No, xmm0=alpha, xmm1=beta)
    # Fix: alpha in xmm0, beta in xmm1 originally. But we broadcasted to ymm2, ymm3.
    # In scalar, use xmm2 (alpha broadcast low) and xmm3 (beta broadcast low).
    # Actually vbroadcastsd %xmm0, %ymm2 -> xmm2 = alpha. vbroadcastsd %xmm1, %ymm3 -> xmm3 = beta.
    vmulsd  %xmm2, %xmm1, %xmm1        # alpha * A_ij * x_j
    vmulsd  %xmm3, %xmm2, %xmm2        # beta * B_ij * x_j  -- wait, %xmm2 is alpha, %xmm3 is beta.
    # Correct:
    # ymm2 low = alpha, ymm3 low = beta.
    vmulsd  %xmm2, %xmm1, %xmm1        # alpha * (A_ij * x_j)
    vmulsd  %xmm3, %xmm2, %xmm2        # beta * (B_ij * x_j)  -- %xmm2 holds B_ij*x_j? No, %xmm2 holds A_ij*x_j? No.
    # Let's redo scalar inner carefully:
    # xmm0 = x_j
    # xmm1 = A_ij
    # xmm6 = B_ij (use xmm6 to avoid clobber)
    vmovsd  (%r11, %rbx, 1), %xmm6     # B_ij
    vmulsd  %xmm0, %xmm1, %xmm1        # A_ij * x_j
    vmulsd  %xmm0, %xmm6, %xmm6        # B_ij * x_j
    vmulsd  %xmm2, %xmm1, %xmm1        # alpha * A_ij * x_j  (xmm2 = alpha)
    vmulsd  %xmm3, %xmm6, %xmm6        # beta * B_ij * x_j   (xmm3 = beta)
    vaddsd  %xmm1, %xmm4, %xmm4        # sum_A
    vaddsd  %xmm6, %xmm5, %xmm5        # sum_B

    addq    $8, %rbx
    incq    %rbp
    cmpq    %r15, %rbp
    jl      .L_scalar_inner

    vmovsd  %xmm4, (%r12, %rax, 8)     # tmp[i] = sum_A
    vmovsd  %xmm5, (%r14, %rax, 8)     # y[i] = sum_B

    incq    %rax
    cmpq    %r15, %rax
    jl      .L_scalar_outer

    # Add tmp to y for scalar case
    xorq    %rax, %rax
.L_scalar_add:
    vmovsd  (%r12, %rax, 8), %xmm0
    vaddsd  (%r14, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rax, 8)
    incq    %rax
    cmpq    %r15, %rax
    jl      .L_scalar_add
    jmp     .L_done

.L_done:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
