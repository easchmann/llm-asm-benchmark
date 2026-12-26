.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (w, x, y, z)
    movq    56(%rsp), %r10      # w
    movq    64(%rsp), %r11      # x
    movq    72(%rsp), %r12      # y
    movq    80(%rsp), %r13      # z

    # Register arguments:
    # %rdi = n, %xmm0 = alpha, %xmm1 = beta
    # %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2

    # Save alpha, beta for later use
    vmovapd %xmm0, %xmm6        # alpha
    vmovapd %xmm1, %xmm7        # beta

    # Move n to callee-saved register
    movq    %rdi, %rbx          # n

    # Copy v1, v2 bases (caller-saved) because we will overwrite %rcx, %r9
    movq    %rcx, %r10          # v1 base
    movq    %r9,  %r11          # v2 base

    # Compute n_vec = n / 4
    movq    %rbx, %rax
    shrq    $2, %rax
    movq    %rax, %rbp          # n_vec

    # Compute row_stride = n * 8
    movq    %rbx, %r15
    salq    $3, %r15            # row_stride

    # Initialize current_row = A
    movq    %rsi, %r14          # current_row

    # ------------------------------------------------------------
    # Step 1: A += u1*v1^T + u2*v2^T
    # ------------------------------------------------------------
    xorq    %rax, %rax          # i = 0

.Lstep1_i_loop:
    # Load u1[i], u2[i] and broadcast to YMM
    vmovsd  (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0           # u1_i
    vmovsd  (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1           # u2_i

    # Set up inner loop pointers
    movq    %r10, %r12          # v1_ptr
    movq    %r11, %r13          # v2_ptr
    movq    %r14, %rdi          # a_ptr = current_row
    movq    %rbp, %rcx          # inner loop counter = n_vec

    testq   %rcx, %rcx
    jz      .Lstep1_vec_end

.Lstep1_vec_loop:
    vmovupd (%r12), %ymm2
    vmovupd (%r13), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%rdi), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lstep1_vec_loop

.Lstep1_vec_end:
    # Remainder elements (n % 4)
    movq    %rbp, %r9
    salq    $2, %r9                     # r9 = n_vec * 4
    cmpq    %rbx, %r9
    jge     .Lstep1_i_end

.Lstep1_scalar_loop:
    vmovsd  (%r10,%r9,8), %xmm2
    vmovsd  (%r11,%r9,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r14,%r9,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%r9,8)
    incq    %r9
    cmpq    %rbx, %r9
    jl      .Lstep1_scalar_loop

.Lstep1_i_end:
    incq    %rax
    addq    %r15, %r14                  # current_row += row_stride
    cmpq    %rbx, %rax
    jl      .Lstep1_i_loop

    # ------------------------------------------------------------
    # Step 2: x += beta * (A^T * y) + z
    # ------------------------------------------------------------
    vbroadcastsd %xmm7, %ymm7           # beta vector

    # Use running pointers for column chunks
    movq    %rsi, %r14                  # col_ptr = A
    movq    %r13, %r8                   # z_ptr = z
    movq    %r11, %r9                   # x_ptr = x
    xorq    %rax, %rax                  # chunk index

.Lstep2_chunk_loop:
    vxorpd  %ymm0, %ymm0, %ymm0         # accumulator

    # Inner loop over j
    movq    %r12, %r10                  # y_ptr = y base
    movq    %rbx, %rcx                  # j counter = n

    testq   %rcx, %rcx
    jz      .Lstep2_j_end

.Lstep2_j_loop:
    vmovsd  (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r14), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %r10
    addq    %r15, %r14                  # col_ptr += row_stride
    decq    %rcx
    jnz     .Lstep2_j_loop

.Lstep2_j_end:
    vmulpd  %ymm7, %ymm0, %ymm0         # * beta
    vmovupd (%r8), %ymm1                # load z chunk
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r9), %ymm1                # load x chunk
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)                # store x chunk

    # Advance to next chunk
    addq    $32, %r14
    addq    $32, %r8
    addq    $32, %r9
    incq    %rax
    cmpq    %rbp, %rax
    jl      .Lstep2_chunk_loop

    # Remainder i (scalar)
    movq    %rbp, %rax
    salq    $2, %rax                    # rax = rem_start
    cmpq    %rbx, %rax
    jge     .Lstep2_end

.Lstep2_scalar_i_loop:
    vxorpd  %xmm0, %xmm0, %xmm0         # accumulator
    movq    %r12, %r10                  # y_ptr = y base
    leaq    (%rsi,%rax,8), %rdi         # col_ptr = A + i*8
    movq    %rbx, %rcx                  # j counter

.Lstep2_scalar_j_loop:
    vmovsd  (%r10), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r10
    addq    %r15, %rdi
    decq    %rcx
    jnz     .Lstep2_scalar_j_loop

    vmulsd  %xmm7, %xmm0, %xmm0         # * beta
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0 # + z[i]
    vaddsd  (%r11,%rax,8), %xmm0, %xmm0 # + x[i]
    vmovsd  %xmm0, (%r11,%rax,8)        # store x[i]

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lstep2_scalar_i_loop

.Lstep2_end:

    # ------------------------------------------------------------
    # Step 3: w += alpha * (A * x)
    # ------------------------------------------------------------
    # Precompute remainder count
    movq    %rbx, %r9
    andq    $3, %r9                     # rem_count = n % 4

    # Initialize row_ptr = A
    movq    %rsi, %rdi
    xorq    %rax, %rax                  # i = 0

.Lstep3_i_loop:
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator
    movq    %r11, %r8                   # x_ptr = x base
    movq    %rbp, %rcx                  # vector loop counter = n_vec

    testq   %rcx, %rcx
    jz      .Lstep3_vec_end

.Lstep3_vec_loop:
    vmovupd (%r8), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lstep3_vec_loop

.Lstep3_vec_end:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0         # sum in low 64 bits

    # Scalar remainder
    movq    %r9, %rcx                   # rem_count
    testq   %rcx, %rcx
    jz      .Lstep3_scalar_end

.Lstep3_scalar_loop:
    vmovsd  (%r8), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lstep3_scalar_loop

.Lstep3_scalar_end:
    vmulsd  %xmm6, %xmm0, %xmm0         # * alpha
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0 # + w[i]
    vmovsd  %xmm0, (%r10,%rax,8)        # store w[i]

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lstep3_i_loop

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
