.section .text
.balign 32
.globl gemm
.type gemm, @function

gemm:
    # Stack layout on entry (System V AMD64 ABI):
    # 0(%rsp)   : Return Address
    # 8(%rsp)   : Arg 7 (A, double*)
    # 16(%rsp)  : Arg 8 (B, double*)
    # Register Args:
    # RDI = ni, RSI = nj, RDX = nk
    # RCX = alpha (double bits), R8 = beta (double bits)
    # R9  = C (double*)

    # 1. Save arguments passed in registers that we need later or that are volatile
    #    and save callee-saved registers we will use (RBX, R12-R15).
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack layout now (RSP points to saved R15):
    # 0(%rsp)   : R15
    # 8(%rsp)   : R14
    # 16(%rsp)  : R13
    # 24(%rsp)  : R12
    # 32(%rsp)  : RBX
    # 40(%rsp)  : Return Address
    # 48(%rsp)  : Arg 7 (A)
    # 56(%rsp)  : Arg 8 (B)

    # 2. Save alpha (RCX) and beta (R8) to stack slots BELOW current RSP (Red Zone / Shadow space)
    #    We allocate 32 bytes: -32(%rsp) for alpha, -24(%rsp) for beta, -16(%rsp)/-8(%rsp) scratch.
    subq $32, %rsp
    movq %rcx, -32(%rsp)      # Save alpha
    movq %r8, -24(%rsp)       # Save beta

    # 3. Move register arguments to callee-saved registers
    movq %rdi, %r12           # R12 = ni
    movq %rsi, %r13           # R13 = nj
    movq %rdx, %r14           # R14 = nk
    movq %r9, %r15            # R15 = C

    # 4. Load stack arguments A and B
    movq 48(%rsp), %rbx       # RBX = A (Arg 7)
    movq 56(%rsp), %rsi       # RSI = B (Arg 8) -- use RSI as callee-saved temp

    # 5. Load alpha, beta into XMM, broadcast to YMM
    movsd -32(%rsp), %xmm0    # alpha
    movsd -24(%rsp), %xmm1    # beta
    vbroadcastsd %xmm0, %ymm2 # YMM2 = alpha_vec
    vbroadcastsd %xmm1, %ymm3 # YMM3 = beta_vec

    # Constants
    movq $8, %r10             # sizeof(double) = 8 (used for scaling indices if needed, here implicit in addressing)
    xorq %rdi, %rdi           # RDI = i = 0 (Outer loop counter)

.L_loop_i:
    cmpq %r12, %rdi
    jge .L_end_i              # if (i >= ni) exit

    # --- Scale C[i, :] by beta ---
    # C_row = C + i * nj
    movq %rdi, %rax
    imulq %r13, %rax          # RAX = i * nj
    leaq (%r15, %rax, 8), %r9 # R9 = &C[i*nj] (byte pointer)

    # Vectorized Scale (4 doubles per iter)
    movq %r13, %rcx           # RCX = nj
    shrq $2, %rcx             # RCX = nj / 4
    xorq %rax, %rax           # RAX = j_offset = 0
    testq %rcx, %rcx
    jz .L_scale_rem

.L_scale_vec:
    vmovupd (%r9, %rax, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9, %rax, 8)
    addq $4, %rax
    decq %rcx
    jnz .L_scale_vec

.L_scale_rem:
    # Scalar remainder (nj % 4)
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
    # A_row = A + i * nk
    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%rbx, %rax, 8), %rdx # RDX = &A[i*nk] (byte pointer)

    # Middle loop: k = 0 .. nk-1
    xorq %rcx, %rcx           # RCX = k = 0

.L_loop_k:
    cmpq %r14, %rcx
    jge .L_end_k

    # Load A[i, k], broadcast, mul alpha -> YMM4
    movsd (%rdx, %rcx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd %ymm2, %ymm4, %ymm4   # YMM4 = alpha * A[i,k]

    # B_row = B + k * nj
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%rsi, %rax, 8), %rax   # RAX = &B[k*nj] (byte pointer)

    # Inner loop: j = 0 .. nj-1 step 4
    # Save outer loop counter 'i' (RDI) to stack (Red Zone safe: -8(%rsp) relative to current RSP)
    movq %rdi, -8(%rsp)
    movq %r13, %rdi           # RDI = nj
    shrq $2, %rdi             # RDI = nj / 4
    xorq %r8, %r8             # R8 = j_offset = 0
    testq %rdi, %rdi
    jz .L_inner_rem

.L_inner_vec:
    # FMA: C[j:j+4] += (alpha*Aik) * B[k, j:j+4]
    # YMM4 = alpha*Aik, Mem = B, Dest = C
    vfmadd231pd (%rax, %r8, 8), %ymm4, %ymm5  # YMM5 = C + YMM4 * B  (Wait, vfmadd231pd: a * b + c. a=mem, b=ymm4, c=ymm5)
    # Correct usage: Load C first, or use vfmadd213pd / vfmadd231pd with correct operand order.
    # vfmadd231pd m, ymm4, ymm5  -> ymm5 = ymm4 * m + ymm5
    # So we need C in YMM5.
    vmovupd (%r9, %r8, 8), %ymm5
    vfmadd231pd (%rax, %r8, 8), %ymm4, %ymm5
    vmovupd %ymm5, (%r9, %r8, 8)
    
    addq $4, %r8
    decq %rdi
    jnz .L_inner_vec

.L_inner_rem:
    # Restore i
    movq -8(%rsp), %rdi
    # Remainder nj % 4
    movq %r13, %rdi
    andq $3, %rdi
    jz .L_inner_done

.L_inner_scalar:
    # XMM4 holds alpha*Aik (low 64 bits of YMM4)
    movsd (%r9, %r8, 8), %xmm5     # C[j]
    movsd (%rax, %r8, 8), %xmm6    # B[k,j]
    mulsd %xmm4, %xmm6             # alpha*Aik * B[k,j]
    addsd %xmm6, %xmm5             # C[j] += ...
    movsd %xmm5, (%r9, %r8, 8)
    incq %r8
    decq %rdi
    jnz .L_inner_scalar

.L_inner_done:
    incq %rcx                 # k++
    jmp .L_loop_k

.L_end_k:
    incq %rdi                 # i++
    jmp .L_loop_i

.L_end_i:
    # Cleanup stack
    addq $32, %rsp            # Restore shadow space

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gemm, .-gemm
