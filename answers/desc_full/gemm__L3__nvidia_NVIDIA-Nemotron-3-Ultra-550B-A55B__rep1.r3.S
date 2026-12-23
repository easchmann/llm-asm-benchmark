.section .text
.globl gemm
.type gemm, @function
.align 16

gemm:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack alignment: 6 pushes = 48 bytes, entry RSP%16=8 -> 8+48=56%16=8
    subq    $8, %rsp            # Align to 16 bytes (56+8=64)

    # Arguments at entry:
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R8 = C, R9 = A
    # [RSP+72] = B (8th argument: 6 pushes*8=48 + 8 alignment + 16 for return addr + 8 for 7th arg)

    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %r9, %rbx           # rbx = A (base)
    movq    %r8, %rbp           # rbp = C (base)
    movq    72(%rsp), %r15      # r15 = B (base) - FIXED OFFSET

    # Precompute strides in bytes
    movq    %r13, %r9           # r9 = nj
    shlq    $3, %r9             # r9 = nj * 8 (C row stride / B row stride)
    movq    %r14, %r10
    shlq    $3, %r10            # r10 = nk * 8 (A row stride)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0  # ymm0 = alpha (vector)
    vbroadcastsd  %xmm1, %ymm1  # ymm1 = beta  (vector)

    # Main loop over k (0 .. nk-1)
    xorq    %rdx, %rdx          # k = 0

.k_loop:
    # Compute B_row_base = B + k * nj * 8
    movq    %rdx, %rax
    imulq   %r13, %rax          # k * nj
    shlq    $3, %rax            # * 8
    leaq    (%r15,%rax), %rsi   # rsi = B_row_base

    # Loop over i (0 .. ni-1)
    xorq    %rdi, %rdi          # i = 0

.i_loop:
    # Compute A_ik address: A + i*nk*8 + k*8
    movq    %rdi, %rax
    imulq   %r14, %rax          # i * nk
    addq    %rdx, %rax          # + k
    shlq    $3, %rax            # * 8
    movsd   (%rbx,%rax), %xmm2  # Load A_ik
    mulsd   %xmm0, %xmm2        # xmm2 = alpha * A_ik
    vbroadcastsd %xmm2, %ymm2   # ymm2 = broadcast(alpha * A_ik)

    # Compute C_row_base = C + i * nj * 8
    movq    %rdi, %rcx
    imulq   %r13, %rcx          # i * nj
    shlq    $3, %rcx            # * 8
    leaq    (%rbp,%rcx), %r8    # r8 = C_row_base

    # Vectorized j-loop (step 4 doubles = 32 bytes)
    xorq    %r11, %r11          # j_byte_offset = 0
    # Vector loop limit: (nj - 4) * 8 (signed)
    leaq    -32(%r9), %rax      # rax = vector_limit (byte offset)

.vector_j_loop:
    cmpq    %rax, %r11
    jg      .scalar_j_loop      # SIGNED compare: if j_offset > limit, handle remainder

    vmovupd (%rsi,%r11), %ymm3      # Load B[k, j:j+4]
    vmovupd (%r8,%r11), %ymm4       # Load C[i, j:j+4]

    testq   %rdx, %rdx
    jnz     .accumulate_vec

    # k == 0: C = beta * C + alpha * A_ik * B_kj
    vmulpd  %ymm1, %ymm4, %ymm4       # C *= beta
    vmulpd  %ymm2, %ymm3, %ymm3       # alpha*A_ik * B
    vaddpd  %ymm3, %ymm4, %ymm4       # C += ...
    jmp     .store_vec

.accumulate_vec:
    # k > 0: C += alpha * A_ik * B_kj
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4

.store_vec:
    vmovupd %ymm4, (%r8,%r11)         # Store C[i, j:j+4]
    addq    $32, %r11                 # j += 4
    jmp     .vector_j_loop

.scalar_j_loop:
    cmpq    %r9, %r11                 # Compare j_offset with nj*8
    jae     .next_i

    movsd   (%rsi,%r11), %xmm3        # Load B[k, j]
    movsd   (%r8,%r11), %xmm4         # Load C[i, j]

    testq   %rdx, %rdx
    jnz     .accumulate_scalar

    # k == 0
    mulsd   %xmm1, %xmm4              # C *= beta
    mulsd   %xmm2, %xmm3              # alpha*A_ik * B
    addsd   %xmm3, %xmm4              # C += ...
    jmp     .store_scalar

.accumulate_scalar:
    # k > 0
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4

.store_scalar:
    movsd   %xmm4, (%r8,%r11)         # Store C[i, j]
    addq    $8, %r11                  # j += 1
    jmp     .scalar_j_loop

.next_i:
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .i_loop

    # Next k
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .k_loop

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
