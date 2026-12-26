.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # Stack (after 6 pushes, rsp % 16 == 8, args start at 56(%rsp)):
    # 56(%rsp) = tmp, 64(%rsp) = A, 72(%rsp) = B, 80(%rsp) = C, 88(%rsp) = D

    # Save loop bounds to callee-saved registers
    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    # Broadcast alpha, beta to YMM vectors
    vbroadcastsd %xmm0, %ymm2      # ymm2 = alpha_vec
    vbroadcastsd %xmm1, %ymm3      # ymm3 = beta_vec

    # Load pointers into callee-saved registers
    movq 56(%rsp), %r8   # tmp
    movq 64(%rsp), %r9   # A
    movq 72(%rsp), %r10  # B
    movq 80(%rsp), %r11  # C
    # D pointer will be kept on stack and loaded when needed, or use a register.
    # We have r9, r10, r11 used for A, B, C. r8 for tmp. r12-r15 for sizes.
    # rbp, rbx, rax, rcx, rdx, rsi, rdi, rdx available as temporaries.
    # Save D pointer in a register, e.g., we can reuse r9 after A is no longer needed?
    # Kernel 1 uses A, B, tmp. Kernel 2 uses tmp, C, D.
    # So after Kernel 1, we can reuse r9 (A) for D.

    # ============================================================
    # Kernel 1: tmp[i*nj + j] = sum_k alpha * A[i*nk+k] * B[k*nj+j]
    # Loop order: i -> k -> j (vectorized over j by 4)
    # ============================================================
    xorq %rbp, %rbp       # i = 0
.L_loop_i1:
    cmpq %r12, %rbp
    jge .L_end_i1

    # Zero tmp row i (nj elements)
    movq %rbp, %rax
    imulq %r13, %rax      # rax = i * nj
    leaq (%r8,%rax,8), %rdi   # rdi = tmp + i*nj*8
    vxorps %ymm0, %ymm0, %ymm0
    movq %r13, %rcx
    shrq $2, %rcx         # nj / 4
    jz .L_zero_rem1
.L_zero_vec1:
    vmovups %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .L_zero_vec1
.L_zero_rem1:
    movq %r13, %rcx
    andq $3, %rcx         # nj % 4
    jz .L_done_zero1
.L_zero_scalar1:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .L_zero_scalar1
.L_done_zero1:

    # Loop over k
    xorq %rbx, %rbx       # k = 0
.L_loop_k1:
    cmpq %r14, %rbx
    jge .L_end_k1

    # Load A[i*nk + k] and broadcast
    movq %rbp, %rax
    imulq %r14, %rax      # rax = i * nk
    addq %rbx, %rax       # rax = i*nk + k
    movsd (%r9,%rax,8), %xmm4
    vbroadcastsd %xmm4, %ymm4    # ymm4 = A_ik

    # Multiply by alpha: ymm4 = alpha * A_ik
    vmulpd %ymm2, %ymm4, %ymm4

    # B row k: B + k*nj
    movq %rbx, %rax
    imulq %r13, %rax      # rax = k * nj
    leaq (%r10,%rax,8), %rsi  # rsi = B + k*nj*8

    # tmp row i: tmp + i*nj
    movq %rbp, %rax
    imulq %r13, %rax      # rax = i * nj
    leaq (%r8,%rax,8), %rdi   # rdi = tmp + i*nj*8

    # Vector loop over j (step 4)
    xorq %rax, %rax
    movq %r13, %rcx
    shrq $2, %rcx         # nj / 4
    jz .L_rem_j1
.L_vec_j1:
    vmovupd (%rsi,%rax,8), %ymm5     # load 4 B[k][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5       # alpha * A_ik * B_kj
    vaddpd (%rdi,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rax,8)     # store to tmp
    addq $4, %rax
    decq %rcx
    jnz .L_vec_j1

.L_rem_j1:
    movq %r13, %rcx
    andq $3, %rcx         # nj % 4
    jz .L_done_j1
    movq %rax, %rdx
.L_scalar_j1:
    movsd (%rsi,%rdx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd (%rdi,%rdx,8), %xmm5
    movsd %xmm5, (%rdi,%rdx,8)
    addq $1, %rdx
    decq %rcx
    jnz .L_scalar_j1

.L_done_j1:
    addq $1, %rbx         # k++
    jmp .L_loop_k1
.L_end_k1:
    addq $1, %rbp         # i++
    jmp .L_loop_i1
.L_end_i1:

    # ============================================================
    # Kernel 2: D[i*nl + j] = beta * D[i*nl + j] + sum_k tmp[i*nj+k] * C[k*nl+j]
    # Loop order: i -> k -> j (vectorized over j by 4)
    # ============================================================
    # Reuse r9 for D pointer (A no longer needed)
    movq 88(%rsp), %r9    # D

    xorq %rbp, %rbp       # i = 0
.L_loop_i2:
    cmpq %r12, %rbp
    jge .L_end_i2

    # Scale D row i by beta (nl elements)
    movq %rbp, %rax
    imulq %r15, %rax      # rax = i * nl
    leaq (%r9,%rax,8), %rdi   # rdi = D + i*nl*8

    # Vectorized scale by beta
    vmovapd %ymm3, %ymm0  # ymm0 = beta_vec
    movq %r15, %rcx
    shrq $2, %rcx         # nl / 4
    jz .L_scale_rem1
.L_scale_vec1:
    vmovupd (%rdi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .L_scale_vec1
.L_scale_rem1:
    movq %r15, %rcx
    andq $3, %rcx         # nl % 4
    jz .L_done_scale1
.L_scale_scalar1:
    movsd (%rdi), %xmm0
    mulsd %xmm1, %xmm0    # xmm1 still holds beta (caller-saved, not overwritten)
    movsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .L_scale_scalar1
.L_done_scale1:

    # Loop over k (0..nj-1)
    xorq %rbx, %rbx       # k = 0
.L_loop_k2:
    cmpq %r13, %rbx
    jge .L_end_k2

    # Load tmp[i*nj + k] and broadcast
    movq %rbp, %rax
    imulq %r13, %rax      # rax = i * nj
    addq %rbx, %rax       # rax = i*nj + k
    movsd (%r8,%rax,8), %xmm4   # %r8 = tmp
    vbroadcastsd %xmm4, %ymm4   # ymm4 = tmp_ik

    # C row k: C + k*nl
    movq %rbx, %rax
    imulq %r15, %rax      # rax = k * nl
    leaq (%r11,%rax,8), %rsi    # rsi = C + k*nl*8

    # D row i: D + i*nl
    movq %rbp, %rax
    imulq %r15, %rax      # rax = i * nl
    leaq (%r9,%rax,8), %rdi     # rdi = D + i*nl*8

    # Vector loop over j (step 4)
    xorq %rax, %rax
    movq %r15, %rcx
    shrq $2, %rcx         # nl / 4
    jz .L_rem_j2
.L_vec_j2:
    vmovupd (%rsi,%rax,8), %ymm5     # load 4 C[k][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5       # tmp_ik * C_kj
    vaddpd (%rdi,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rax,8)     # store to D
    addq $4, %rax
    decq %rcx
    jnz .L_vec_j2

.L_rem_j2:
    movq %r15, %rcx
    andq $3, %rcx         # nl % 4
    jz .L_done_j2
    movq %rax, %rdx
.L_scalar_j2:
    movsd (%rsi,%rdx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd (%rdi,%rdx,8), %xmm5
    movsd %xmm5, (%rdi,%rdx,8)
    addq $1, %rdx
    decq %rcx
    jnz .L_scalar_j2

.L_done_j2:
    addq $1, %rbx         # k++
    jmp .L_loop_k2
.L_end_k2:
    addq $1, %rbp         # i++
    jmp .L_loop_i2
.L_end_i2:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
