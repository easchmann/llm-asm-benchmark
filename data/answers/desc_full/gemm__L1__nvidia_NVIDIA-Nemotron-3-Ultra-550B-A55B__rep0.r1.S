.section .text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Broadcast alpha and beta to YMM registers for vector use
    vbroadcastsd %xmm0, %ymm0        # ymm0 = valpha (alpha in all 4 lanes)
    vbroadcastsd %xmm1, %ymm1        # ymm1 = vbeta  (beta  in all 4 lanes)

    # Save arguments into registers that survive across loops
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # C (base pointer)
    # %r8 = A (base), %r9 = B (base)

    # Precompute nj*8 for byte-stride of B rows
    leaq (,%r13,8), %rcx               # %rcx = nj8 = nj * 8

    xorq %r10, %r10    # i = 0

.loop_i:
    cmpq %r10, %r12
    jge .end_i

    # Compute C_row = C + i * nj * 8
    movq %r10, %rax
    mulq %r13                   # rax = i * nj (elements)
    leaq (%r15,%rax,8), %rbx    # rbx = C_row (byte pointer)

    # Compute A_row = A + i * nk * 8
    movq %r10, %rax
    mulq %r14                   # rax = i * nk (elements)
    leaq (%r8,%rax,8), %r11     # r11 = A_row (byte pointer)

    xorq %rdx, %rdx             # col_offset = 0 (in elements)

.loop_j_super:
    cmpq %rdx, %r13
    jge .end_j_super

    # Check if at least 16 columns remain
    leaq 16(%rdx), %rax
    cmpq %rax, %r13
    jg .scalar_cleanup_row      # fewer than 16 columns left -> scalar cleanup

    # Load 4 C vectors (each 4 doubles = 32 bytes)
    vmovupd (%rbx,%rdx,8), %ymm4
    vmovupd 32(%rbx,%rdx,8), %ymm5
    vmovupd 64(%rbx,%rdx,8), %ymm6
    vmovupd 96(%rbx,%rdx,8), %ymm7

    # Scale by beta: C = beta * C
    vmulpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm1, %ymm5, %ymm5
    vmulpd %ymm1, %ymm6, %ymm6
    vmulpd %ymm1, %ymm7, %ymm7

    # Initialize B_row to start of B (k=0)
    movq %r9, %rsi              # rsi = B_row (byte pointer)
    xorq %rdi, %rdi             # k = 0

.loop_k:
    cmpq %rdi, %r14
    jge .end_k

    # Load A[i][k] and broadcast to YMM
    vmovsd (%r11,%rdi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = A[i][k] in all lanes
    # Multiply by alpha: ymm2 = alpha * A[i][k]
    vmulpd %ymm0, %ymm2, %ymm2

    # Load B vectors and accumulate: C += alpha * A * B
    vmovupd (%rsi,%rdx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4

    vmovupd 32(%rsi,%rdx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5

    vmovupd 64(%rsi,%rdx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm6, %ymm6

    vmovupd 96(%rsi,%rdx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm7, %ymm7

    incq %rdi
    addq %rcx, %rsi             # B_row += nj*8 (advance to next row of B)
    jmp .loop_k

.end_k:
    # Store updated C vectors
    vmovupd %ymm4, (%rbx,%rdx,8)
    vmovupd %ymm5, 32(%rbx,%rdx,8)
    vmovupd %ymm6, 64(%rbx,%rdx,8)
    vmovupd %ymm7, 96(%rbx,%rdx,8)

    addq $16, %rdx
    jmp .loop_j_super

.end_j_super:
    # All columns processed in vector blocks (nj multiple of 16)
    jmp .next_i

.scalar_cleanup_row:
    # Process remaining columns (1-15) with scalar code
    movq %rdx, %rsi             # j = current column offset (elements)

.scalar_j_loop:
    cmpq %rsi, %r13
    jge .next_i

    # Load C[i][j] and scale by beta
    movsd (%rbx,%rsi,8), %xmm4
    mulsd %xmm1, %xmm4          # xmm1 = beta (scalar)

    # Initialize B_row to start of B (k=0)
    movq %r9, %rdx              # rdx = B_row (byte pointer)
    xorq %rdi, %rdi             # k = 0

.scalar_k_loop:
    cmpq %rdi, %r14
    jge .scalar_k_done

    # Load A[i][k]
    movsd (%r11,%rdi,8), %xmm2
    mulsd %xmm0, %xmm2          # xmm0 = alpha (scalar)

    # Load B[k][j]
    movsd (%rdx,%rsi,8), %xmm3

    # Accumulate: C += alpha * A * B
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm4

    incq %rdi
    addq %rcx, %rdx             # B_row += nj*8
    jmp .scalar_k_loop

.scalar_k_done:
    # Store C[i][j]
    movsd %xmm4, (%rbx,%rsi,8)

    incq %rsi
    jmp .scalar_j_loop

.next_i:
    incq %r10
    jmp .loop_i

.end_i:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
