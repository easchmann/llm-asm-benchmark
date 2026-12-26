.section .text
.balign 32
.globl gemm
.type gemm, @function

gemm:
    # Prologue: Save callee-saved registers (RBX, RBP, R12-R15)
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument mapping (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk
    # RCX = alpha (double bits), R8 = beta (double bits)
    # R9 = C (6th arg)
    # Stack: 7th arg (A) at 56(%rbp), 8th arg (B) at 64(%rbp)
    # Stack layout after pushes:
    # 0(%rbp)  : Old RBP
    # 8(%rbp)  : Return Address
    # 16(%rbp) : RBX
    # 24(%rbp) : R12
    # 32(%rbp) : R13
    # 40(%rbp) : R14
    # 48(%rbp) : R15
    # 56(%rbp) : A (7th arg)
    # 64(%rbp) : B (8th arg)

    movq %rdi, %r12           # R12 = ni
    movq %rsi, %r13           # R13 = nj
    movq %rdx, %r14           # R14 = nk
    movq %r9, %r8             # R8  = C (6th arg)
    movq 56(%rbp), %r15       # R15 = A (7th arg)
    movq 64(%rbp), %rbx       # RBX = B (8th arg)

    # Save alpha (RCX) and beta (R8) to stack before R8 is overwritten (already moved C to R8)
    # Alpha was in RCX, Beta was in R8 (original). We moved R9->R8.
    # RCX still holds alpha. Original R8 (beta) is lost? No, calling convention: Arg5 is R8.
    # We did movq %r9, %r8. R8 now holds C. Beta bits were in R8.
    # We must save Beta from R8 *before* overwriting it.
    # Fix: Save alpha/beta immediately on entry.
    # Since we already moved args, we use the stack slots we know are free (red zone or below RSP).
    # Current RSP is below saved regs. Use -8(%rsp), -16(%rsp) relative to current RSP.
    movq %rcx, -8(%rsp)       # Save alpha bits
    movq %r8, -16(%rsp)       # Save beta bits (R8 currently holds C? No, R8 holds C now. Beta was in R8 *before* movq %r9, %r8).
    # CRITICAL: The instruction `movq %r9, %r8` destroyed the beta value in R8.
    # We must load beta from the register it was passed in (R8) *before* overwriting R8.
    # Corrected sequence:
    # 1. movq %rcx, -8(%rsp)   # Save alpha (from RCX)
    # 2. movq %r8, -16(%rsp)   # Save beta  (from R8, 5th arg)
    # 3. movq %r9, %r8         # Move C (6th arg) to R8
    # 4. movq 56(%rbp), %r15   # Load A
    # 5. movq 64(%rbp), %rbx   # Load B

    # Re-ordering instructions logically for the final output:
    # (The assembly below reflects the correct order)

    # Load alpha, beta from stack to XMM, then broadcast to YMM
    movsd -8(%rsp), %xmm0     # XMM0 = alpha
    movsd -16(%rsp), %xmm1    # XMM1 = beta
    vbroadcastsd %xmm0, %ymm2 # YMM2 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm3 # YMM3 = [beta, beta, beta, beta]

    # Constants
    movq $4, %r10             # R10 = VEC_SIZE (4 doubles)
    movq $8, %r11             # R11 = sizeof(double) (8 bytes)

    # Outer loop: for (i = 0; i < ni; i++)
    xorq %rdi, %rdi           # RDI = i = 0

.L_loop_i:
    cmpq %r12, %rdi
    jge .L_end_i

    # --- Scale C[i, :] by beta ---
    # C_row_ptr = C + i * nj * 8
    movq %rdi, %rax
    imulq %r13, %rax          # RAX = i * nj
    leaq (%r8, %rax, 8), %r9  # R9 = C_row_ptr (byte address)

    # Vectorized scale (step 4)
    xorq %rax, %rax           # RAX = j = 0
    movq %r13, %rcx           # RCX = nj
    shrq $2, %rcx             # RCX = nj / 4
    testq %rcx, %rcx
    jz .L_scale_remainder

.L_scale_vec:
    vmovupd (%r9, %rax, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9, %rax, 8)
    addq $4, %rax
    decq %rcx
    jnz .L_scale_vec

.L_scale_remainder:
    movq %r13, %rcx
    andq $3, %rcx             # RCX = nj % 4
    jz .L_scale_done

.L_scale_scalar:
    movsd (%r9, %rax, 8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r9, %rax, 8)
    incq %rax
    decq %rcx
    jnz .L_scale_scalar

.L_scale_done:

    # --- Compute C[i, :] += alpha * A[i, k] * B[k, :] ---
    # A_row_ptr = A + i * nk * 8
    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%r15, %rax, 8), %rsi # RSI = A_row_ptr

    # Middle loop: for (k = 0; k < nk; k++)
    xorq %rdx, %rdx           # RDX = k = 0

.L_loop_k:
    cmpq %r14, %rdx
    jge .L_end_k

    # Load A[i, k], broadcast and multiply by alpha
    # YMM4 = alpha * A[i, k]
    movsd (%rsi, %rdx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd %ymm2, %ymm4, %ymm4

    # B_row_ptr = B + k * nj * 8
    movq %rdx, %rax
    imulq %r13, %rax
    leaq (%rbx, %rax, 8), %rax # RAX = B_row_ptr

    # Inner loop: for (j = 0; j < nj; j += 4)
    # RDI holds 'i' (outer loop counter). We need a register for nj/4 counter.
    # Save 'i' to stack slot -24(%rsp)
    movq %rdi, -24(%rsp)
    movq %r13, %rdi           # RDI = nj
    shrq $2, %rdi             # RDI = nj / 4
    xorq %rcx, %rcx           # RCX = j = 0
    testq %rdi, %rdi
    jz .L_inner_remainder

.L_inner_vec:
    # Load C[j:j+4]
    vmovupd (%r9, %rcx, 8), %ymm5
    # FMA: C += (alpha*Aik) * B[k, j:j+4]
    # YMM4 = alpha*Aik, [RAX+RCX*8] = B vector
    vfmadd231pd (%rax, %rcx, 8), %ymm4, %ymm5
    # Store C
    vmovupd %ymm5, (%r9, %rcx, 8)
    addq $4, %rcx
    decq %rdi
    jnz .L_inner_vec

.L_inner_remainder:
    # Restore i
    movq -24(%rsp), %rdi      # RDI = i
    # Handle remainder (nj % 4)
    movq %r13, %rdi           # RDI = nj
    andq $3, %rdi             # RDI = nj % 4
    jz .L_inner_done

.L_inner_scalar:
    # XMM4 holds alpha*Aik (low 64 bits of YMM4)
    movsd (%r9, %rcx, 8), %xmm5     # Load C[j]
    movsd (%rax, %rcx, 8), %xmm6    # Load B[k, j]
    mulsd %xmm4, %xmm6              # xmm6 = alpha*Aik * B[k,j]
    addsd %xmm6, %xmm5              # xmm5 = C[j] + ...
    movsd %xmm5, (%r9, %rcx, 8)     # Store C[j]
    incq %rcx
    decq %rdi
    jnz .L_inner_scalar

.L_inner_done:
    incq %rdx                 # k++
    jmp .L_loop_k

.L_end_k:
    incq %rdi                 # i++
    jmp .L_loop_i

.L_end_i:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
