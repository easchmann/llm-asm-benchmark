.section .text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument registers (System V AMD64):
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # RCX = C, R8 = A, R9 = B

    # Move arguments to callee-saved registers for persistence
    movq %rdi, %rbx       # RBX = ni (outer loop counter)
    movq %rsi, %r12       # R12 = nj (column count)
    movq %rcx, %r13       # R13 = C_base
    movq %r8,  %r14       # R14 = A_base
    movq %r9,  %r15       # R15 = B_base

    # Precompute strides (in bytes)
    movq %rsi, %rbp       # RBP = nj_stride = nj * 8
    shlq $3, %rbp
    movq %rdx, %r10       # R10 = nk_stride = nk * 8
    shlq $3, %r10

    # Current row pointers
    movq %r13, %r8        # R8 = C_row (starts at C_base)
    movq %r14, %r9        # R9 = A_row (starts at A_base)

    # Broadcast beta to YMM1 for vector scaling
    vbroadcastsd %xmm1, %ymm1

.L_i_loop:
    # ---------------------------------------------------------
    # Scale current C row by beta: C[i][:] *= beta
    # ---------------------------------------------------------
    movq %r8, %rsi                # RSI = C_ptr (travels along row)
    movq %r12, %rax               # RAX = nj / 4 (vector iterations)
    shrq $2, %rax
    testq %rax, %rax
    jz .L_beta_scalar
.L_beta_vec:
    vmovupd (%rsi), %ymm4         # Load 4 doubles
    vmulpd %ymm1, %ymm4, %ymm4    # Multiply by beta
    vmovupd %ymm4, (%rsi)         # Store back
    addq $32, %rsi                # Advance 4 * 8 = 32 bytes
    decq %rax
    jnz .L_beta_vec

.L_beta_scalar:
    movq %r12, %rax               # RAX = nj % 4 (scalar remainder)
    andq $3, %rax
    testq %rax, %rax
    jz .L_k_loop_init
.L_beta_scl:
    vmovsd (%rsi), %xmm4          # Load 1 double
    vmulsd %xmm1, %xmm4, %xmm4    # Multiply by beta (low 64 bits of XMM1)
    vmovsd %xmm4, (%rsi)          # Store back
    addq $8, %rsi
    decq %rax
    jnz .L_beta_scl

    # ---------------------------------------------------------
    # Loop over k: accumulate alpha * A[i][k] * B[k][:]
    # ---------------------------------------------------------
.L_k_loop_init:
    movq %r9, %rcx                # RCX = A_ik_ptr (starts at A_row)
    movq %r15, %rdx               # RDX = B_row (starts at B_base)
    movq %r10, %r11               # R11 = k_counter = nk_stride / 8 = nk
    shrq $3, %r11

.L_k_loop:
    # Load A[i][k] and compute factor = alpha * A[i][k]
    vmovsd (%rcx), %xmm2          # Load A[i][k]
    vmulsd %xmm0, %xmm2, %xmm2    # XMM2 = alpha * A[i][k]  (alpha in XMM0)
    vbroadcastsd %xmm2, %ymm3     # YMM3 = broadcast(factor)

    # Inner loop over j (vectorized by 4)
    movq %r8, %rsi                # RSI = C_ptr = C_row
    movq %rdx, %rdi               # RDI = B_ptr = B_row
    movq %r12, %rax               # RAX = nj / 4
    shrq $2, %rax
    testq %rax, %rax
    jz .L_j_scalar
.L_j_vec:
    vmovupd (%rsi), %ymm4         # Load C[i][j:j+4]
    vmovupd (%rdi), %ymm5         # Load B[k][j:j+4]
    vfmadd231pd %ymm3, %ymm5, %ymm4  # YMM4 = factor * B + C
    vmovupd %ymm4, (%rsi)         # Store updated C
    addq $32, %rsi
    addq $32, %rdi
    decq %rax
    jnz .L_j_vec

.L_j_scalar:
    movq %r12, %rax               # RAX = nj % 4
    andq $3, %rax
    testq %rax, %rax
    jz .L_k_next
.L_j_scl:
    vmovsd (%rsi), %xmm4          # Load C[i][j]
    vmovsd (%rdi), %xmm5          # Load B[k][j]
    vfmadd231sd %xmm3, %xmm5, %xmm4  # XMM4 = factor * B + C
    vmovsd %xmm4, (%rsi)          # Store updated C
    addq $8, %rsi
    addq $8, %rdi
    decq %rax
    jnz .L_j_scl

.L_k_next:
    addq $8, %rcx                 # Advance A_ik_ptr to next k
    addq %rbp, %rdx               # Advance B_row by nj_stride
    decq %r11
    jnz .L_k_loop

    # ---------------------------------------------------------
    # Advance to next row i
    # ---------------------------------------------------------
    addq %rbp, %r8                # C_row += nj_stride
    addq %r10, %r9                # A_row += nk_stride
    decq %rbx
    jnz .L_i_loop

    # Epilogue: restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size gemm, .-gemm
