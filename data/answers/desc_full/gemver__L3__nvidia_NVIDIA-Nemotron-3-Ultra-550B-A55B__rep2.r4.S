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

    # Load stack arguments (w, x, y, z) after pushes
    # Stack layout after 6 pushes: return address at 48(%rsp), then 7th arg at 56(%rsp), etc.
    movq    56(%rsp), %r14      # w
    movq    64(%rsp), %r15      # x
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

    # Save bases in registers
    movq    %rdx, %rbp          # u1_base -> save in callee-saved rbp
    movq    %rcx, %r10          # v1_base
    # u2_base stays in %r8
    movq    %r9,  %r11          # v2_base
    # A_base stays in %rsi

    # Compute row_stride = n * 8
    movq    %rbx, %r9
    salq    $3, %r9             # row_stride

    # ------------------------------------------------------------
    # Step 1: A += u1*v1^T + u2*v2^T
    # ------------------------------------------------------------
    movq    %rsi, %rdi          # current_row = A_base
    xorq    %rax, %rax          # i = 0

.Lstep1_i_loop:
    # Load u1[i], u2[i] and broadcast to YMM
    vmovsd  (%rbp,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0           # u1_i
    vmovsd  (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1           # u2_i

    # Vectorized inner loop over j (4 doubles per iteration)
    movq    %rbx, %rcx
    shrq    $2, %rcx                    # n_vec = n / 4
    testq   %rcx, %rcx
    jz      .Lstep1_vec_end

    xorq    %rdx, %rdx                  # byte offset = 0

.Lstep1_vec_loop:
    vmovupd (%r10,%rdx), %ymm2          # v1 chunk
    vmovupd (%r11,%rdx), %ymm3          # v2 chunk
    vmulpd  %ymm0, %ymm2, %ymm2         # u1_i * v1
    vmulpd  %ymm1, %ymm3, %ymm3         # u2_i * v2
    vaddpd  %ymm3, %ymm2, %ymm2         # sum of outer products
    vmovupd (%rdi,%rdx), %ymm4          # A chunk
    vaddpd  %ymm2, %ymm4, %ymm4         # A += ...
    vmovupd %ymm4, (%rdi,%rdx)          # store back
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lstep1_vec_loop

.Lstep1_vec_end:
    # Remainder elements (n % 4)
    movq    %rdx, %rcx
    shrq    $3, %rcx                    # rcx = n_vec * 4 (element index)
    cmpq    %rbx, %rcx
    jge     .Lstep1_i_end

.Lstep1_scalar_loop:
    vmovsd  (%r10,%rcx,8), %xmm2
    vmovsd  (%r11,%rcx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%rdi,%rcx,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lstep1_scalar_loop

.Lstep1_i_end:
    incq    %rax
    addq    %r9, %rdi                   # current_row += row_stride
    cmpq    %rbx, %rax
    jl      .Lstep1_i_loop

    # ------------------------------------------------------------
    # Step 2: x += beta * (A^T * y) + z
    # ------------------------------------------------------------
    vbroadcastsd %xmm7, %ymm7           # beta vector

    # Number of vector chunks (4 columns per chunk)
    movq    %rbx, %rdx
    shrq    $2, %rdx                    # n_vec in rdx
    salq    $5, %rdx                    # max_chunk_offset = n_vec * 32
    xorq    %rax, %rax                  # chunk_offset = 0

.Lstep2_chunk_loop:
    cmpq    %rdx, %rax
    jge     .Lstep2_chunk_end

    vxorpd  %ymm0, %ymm0, %ymm0         # accumulator for 4 columns

    # Initialize pointers for this chunk
    movq    %r12, %r10                  # y_ptr = y_base
    movq    %rbx, %rcx                  # j counter = n
    leaq    (%rsi, %rax), %rdi          # row_chunk_ptr = A_base + chunk_offset

.Lstep2_j_loop:
    vmovsd  (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm1           # broadcast y[j]
    vmovupd (%rdi), %ymm2               # load 4 elements from row j
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %r10
    addq    %r9, %rdi                   # next row same chunk
    decq    %rcx
    jnz     .Lstep2_j_loop

    vmulpd  %ymm7, %ymm0, %ymm0         # * beta
    vmovupd (%r13, %rax), %ymm1         # load z chunk
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r15, %rax), %ymm1         # load x chunk
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15, %rax)         # store x chunk

    addq    $32, %rax
    jmp     .Lstep2_chunk_loop

.Lstep2_chunk_end:
    # Remainder columns (scalar)
    movq    %rbx, %rax
    shrq    $2, %rax                    # n_vec
    salq    $2, %rax                    # rem_start = n_vec * 4 (element index)
    cmpq    %rbx, %rax
    jge     .Lstep2_end

.Lstep2_scalar_i_loop:
    vxorpd  %xmm0, %xmm0, %xmm0         # accumulator
    movq    %r12, %r10                  # y_ptr = y_base
    leaq    (%rsi,%rax,8), %rdi         # col_ptr = A_base + i*8
    movq    %rbx, %rcx                  # j counter

.Lstep2_scalar_j_loop:
    vmovsd  (%r10), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r10
    addq    %r9, %rdi
    decq    %rcx
    jnz     .Lstep2_scalar_j_loop

    vmulsd  %xmm7, %xmm0, %xmm0         # * beta
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0 # + z[i]
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0 # + x[i]
    vmovsd  %xmm0, (%r15,%rax,8)        # store x[i]

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lstep2_scalar_i_loop

.Lstep2_end:

    # ------------------------------------------------------------
    # Step 3: w += alpha * (A * x)
    # ------------------------------------------------------------
    # Precompute vector and remainder counts
    movq    %rbx, %r10
    shrq    $2, %r10                    # n_vec
    movq    %rbx, %r11
    andq    $3, %r11                    # rem_count = n % 4

    # Initialize row_ptr = A_base
    movq    %rsi, %rdi
    xorq    %rax, %rax                  # i = 0

.Lstep3_i_loop:
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator
    movq    %r15, %r8                   # x_ptr = x_base
    movq    %r10, %rcx                  # vector loop counter = n_vec
    testq   %rcx, %rcx
    jz      .Lstep3_vec_end

.Lstep3_vec_loop:
    vmovupd (%r8), %ymm1                # load x chunk
    vmovupd (%rdi), %ymm2               # load A row chunk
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
    vpermilpd $1, %xmm0, %xmm1          # swap the two doubles
    vaddsd  %xmm1, %xmm0, %xmm0         # sum in low 64 bits

    # Scalar remainder
    movq    %r11, %rcx                  # rem_count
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
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0 # + w[i]
    vmovsd  %xmm0, (%r14,%rax,8)        # store w[i]

    incq    %rax
    # %rdi already points to start of next row after inner loops
    cmpq    %rbx, %rax
    jl      .Lstep3_i_loop

    # Clean up YMM state
    vzeroupper

    # Epilogue: restore callee-saved registers in reverse order
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
