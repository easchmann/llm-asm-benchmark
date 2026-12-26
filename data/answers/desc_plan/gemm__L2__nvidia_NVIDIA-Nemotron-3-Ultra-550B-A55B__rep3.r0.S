.globl gemm
.type gemm, @function

gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp

    # Save arguments to working registers
    # rdi = ni (outer loop counter, counts down)
    # rsi = nj -> save to r10
    # rdx = nk -> save to r11
    # xmm0 = alpha, xmm1 = beta
    # rcx = C (base), r8 = A (base), r9 = B (base)
    movq    %rsi, %r10            # r10 = nj
    movq    %rdx, %r11            # r11 = nk

    # Broadcast alpha and beta to YMM registers (4 doubles each)
    vbroadcastsd  %xmm0, %ymm2    # ymm2 = alpha
    vbroadcastsd  %xmm1, %ymm3    # ymm3 = beta

    # Set up row pointers for C and A
    movq    %rcx, %rbx            # rbx = C_row (current row of C)
    movq    %r8,  %rbp            # rbp = A_row (current row of A)

    # Outer loop over i (rows of A and C)
    testq   %rdi, %rdi
    jle     .L_end_i

.L_loop_i:
    # Middle loop over j (columns of C, vectorized by 4)
    xorq    %rsi, %rsi            # rsi = j = 0

    # Skip vector loop if nj < 4
    cmpq    $3, %r10
    jle     .L_scalar_j_loop

.L_vector_j_loop:
    # Continue while j <= nj - 4  (i.e., j < nj - 3)
    leaq    -3(%r10), %rax        # rax = nj - 3
    cmpq    %rax, %rsi
    jg      .L_scalar_j_loop

    # Load 4 doubles from C[i][j..j+3]
    vmovupd (%rbx,%rsi,8), %ymm4

    # Scale by beta: C_chunk = beta * C_chunk
    vmulpd  %ymm3, %ymm4, %ymm4

    # Inner loop over k
    movq    %r9, %rax             # rax = B_row = B (base)
    xorq    %rdx, %rdx            # rdx = k = 0

    testq   %r11, %r11
    jle     .L_end_k

.L_loop_k:
    # Broadcast A[i][k] to all 4 lanes of ymm5
    vbroadcastsd (%rbp,%rdx,8), %ymm5

    # Load B[k][j..j+3] (4 doubles)
    vmovupd (%rax,%rsi,8), %ymm6

    # Multiply: ymm7 = aik * B_chunk
    vmulpd  %ymm5, %ymm6, %ymm7

    # Fused multiply-add: C_chunk = alpha * ymm7 + C_chunk
    vfmadd231pd %ymm2, %ymm7, %ymm4

    # Advance B_row to next row (stride nj * 8)
    leaq    (%rax,%r10,8), %rax

    incq    %rdx
    cmpq    %r11, %rdx
    jl      .L_loop_k

.L_end_k:
    # Store accumulated result to C[i][j..j+3]
    vmovupd %ymm4, (%rbx,%rsi,8)

    # Next column chunk (j += 4)
    addq    $4, %rsi
    jmp     .L_vector_j_loop

.L_scalar_j_loop:
    # Scalar remainder loop for remaining 1-3 columns
    cmpq    %r10, %rsi
    jge     .L_end_j

    # Load scalar C[i][j]
    movsd   (%rbx,%rsi,8), %xmm4

    # Scale by beta
    mulsd   %xmm1, %xmm4          # xmm4 = beta * C[i][j]

    # Inner k loop (scalar)
    movq    %r9, %rax             # rax = B_row = B
    xorq    %rdx, %rdx            # rdx = k = 0

    testq   %r11, %r11
    jle     .L_end_k_scalar

.L_loop_k_scalar:
    # Load A[i][k]
    movsd   (%rbp,%rdx,8), %xmm5

    # Load B[k][j]
    movsd   (%rax,%rsi,8), %xmm6

    # Multiply A * B
    mulsd   %xmm5, %xmm6

    # Multiply by alpha
    mulsd   %xmm0, %xmm6

    # Accumulate
    addsd   %xmm6, %xmm4

    # Next row of B
    leaq    (%rax,%r10,8), %rax

    incq    %rdx
    cmpq    %r11, %rdx
    jl      .L_loop_k_scalar

.L_end_k_scalar:
    # Store result
    movsd   %xmm4, (%rbx,%rsi,8)

    # Next column
    incq    %rsi
    jmp     .L_scalar_j_loop

.L_end_j:
    # Advance to next row of C and A
    leaq    (%rbx,%r10,8), %rbx   # C_row += nj * 8
    leaq    (%rbp,%r11,8), %rbp   # A_row += nk * 8

    decq    %rdi
    jnz     .L_loop_i

.L_end_i:
    # Epilogue
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
