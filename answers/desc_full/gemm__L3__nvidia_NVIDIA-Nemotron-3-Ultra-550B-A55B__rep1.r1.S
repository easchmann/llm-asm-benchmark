.section .text
.globl gemm
.type gemm, @function
.align 16

gemm:
    # Prologue: Save callee-saved registers and align stack
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # Align stack to 16 bytes (6 pushes = 48, +8 = 56, 8+56=64 aligned)

    # Argument registers (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R8 = C, R9 = A
    # [RSP+64] = B (7th argument on stack)

    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %r9, %rbx           # rbx = A (base)
    movq    %r8, %rbp           # rbp = C (base)
    movq    64(%rsp), %r15      # r15 = B (base)

    # Precompute strides in bytes
    movq    %r14, %r10
    shlq    $3, %r10            # r10 = nk * 8 (A row stride)
    movq    %r13, %r9
    shlq    $3, %r9             # r9  = nj * 8 (C row stride / B row stride)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0  # ymm0 = alpha (vector)
    vbroadcastsd  %xmm1, %ymm1  # ymm1 = beta  (vector)

    # Main loop over k (0 .. nk-1)
    xorq    %rdx, %rdx          # k = 0
    jmp     .k_loop_entry

.k_loop_top:
    incq    %rdx
    cmpq    %r14, %rdx
    jge     .done

.k_loop_entry:
    # Compute B_row_base = B + k * nj * 8
    movq    %rdx, %rax
    imulq   %r13, %rax          # k * nj
    shlq    $3, %rax            # * 8
    leaq    (%r15,%rax), %rsi   # rsi = B_row_base

    # Check if vectorization is possible (nj >= 4)
    cmpq    $4, %r13
    jl      .scalar_i_loop

    # Vectorized i-loop (nj >= 4)
    xorq    %rdi, %rdi          # i = 0
    # Precompute vector loop limit: nj*8 - 32
    leaq    -32(%r9), %r10      # r10 = vector_limit (byte offset)

.vector_i_loop:
    # Compute A_ik address: A + i*nk*8 + k*8
    movq    %rdi, %rax
    imulq   %r14, %rax          # i * nk
    addq    %rdx, %rax          # + k
    shlq    $3, %rax            # * 8
    movsd   (%rbx,%rax), %xmm2  # Load A_ik
    mulsd   %xmm0, %xmm2        # Scale by alpha (xmm0 = alpha scalar)
    vbroadcastsd %xmm2, %ymm2   # ymm2 = broadcast(alpha * A_ik)

    # Compute C_row_base = C + i * nj * 8
    movq    %rdi, %rcx
    imulq   %r13, %rcx          # i * nj
    shlq    $3, %rcx            # * 8
    leaq    (%rbp,%rcx), %r8    # r8 = C_row_base

    # Vectorized j-loop (step 4 doubles = 32 bytes)
    xorq    %r11, %r11          # j_byte_offset = 0

.vector_j_loop:
    cmpq    %r11, %r10          # Compare j_offset with limit (nj*8 - 32)
    ja      .scalar_j_loop      # If j_offset > limit (unsigned), handle remainder

    vmovupd (%rsi,%r11), %ymm3      # Load B[k, j:j+4]
    vmovupd (%r8,%r11), %ymm4       # Load C[i, j:j+4]

    testq   %rdx, %rdx
    jnz     .fma_only_vec

    # k == 0: C = beta * C + alpha * A_ik * B_kj
    vmulpd  %ymm1, %ymm4, %ymm4       # C *= beta
    vfmadd231pd %ymm2, %ymm3, %ymm4   # C += scale * B
    jmp     .store_vec

.fma_only_vec:
    # k > 0: C += alpha * A_ik * B_kj
    vfmadd231pd %ymm2, %ymm3, %ymm4

.store_vec:
    vmovupd %ymm4, (%r8,%r11)         # Store C[i, j:j+4]
    addq    $32, %r11                 # j += 4
    jmp     .vector_j_loop

.scalar_j_loop:
    cmpq    %r9, %r11                 # Compare j_offset with nj*8
    jae     .next_i_vec

    movsd   (%rsi,%r11), %xmm3        # Load B[k, j]
    movsd   (%r8,%r11), %xmm4         # Load C[i, j]

    testq   %rdx, %rdx
    jnz     .fma_only_scalar

    # k == 0
    mulsd   %xmm1, %xmm4              # C *= beta
    vfmadd231sd %xmm2, %xmm3, %xmm4   # C += scale * B
    jmp     .store_scalar

.fma_only_scalar:
    # k > 0
    vfmadd231sd %xmm2, %xmm3, %xmm4

.store_scalar:
    movsd   %xmm4, (%r8,%r11)         # Store C[i, j]
    addq    $8, %r11                  # j += 1
    jmp     .scalar_j_loop

.next_i_vec:
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .vector_i_loop
    jmp     .k_loop_top

# Scalar i-loop (nj < 4)
.scalar_i_loop:
    xorq    %rdi, %rdi          # i = 0

.scalar_i_loop_top:
    # Compute A_ik address
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    movsd   (%rbx,%rax), %xmm2
    mulsd   %xmm0, %xmm2        # xmm2 = alpha * A_ik

    # Compute C_row_base
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    shlq    $3, %rcx
    leaq    (%rbp,%rcx), %r8    # r8 = C_row_base

    xorq    %r11, %r11          # j_byte_offset = 0

.scalar_j_loop_full:
    cmpq    %r9, %r11
    jae     .next_i_scalar

    movsd   (%rsi,%r11), %xmm3
    movsd   (%r8,%r11), %xmm4

    testq   %rdx, %rdx
    jnz     .fma_only_scalar2

    mulsd   %xmm1, %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    jmp     .store_scalar2

.fma_only_scalar2:
    vfmadd231sd %xmm2, %xmm3, %xmm4

.store_scalar2:
    movsd   %xmm4, (%r8,%r11)
    addq    $8, %r11
    jmp     .scalar_j_loop_full

.next_i_scalar:
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .scalar_i_loop_top
    jmp     .k_loop_top

.done:
    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
