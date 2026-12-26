.section .rodata
.align 32
ones_vec:
    .quad 1, 1, 1, 1

.text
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

    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # Stack args: 16(%rsp)=tmp, 24(%rsp)=A, 32(%rsp)=B, 40(%rsp)=C, 48(%rsp)=D
    # NOTE: stack layout relative to %rsp after pushes (rsp aligned to 16 bytes):
    # 0(%rsp)  = old r15
    # 8(%rsp)  = old r14
    # 16(%rsp) = old r13
    # 24(%rsp) = old r12
    # 32(%rsp) = old rbx
    # 40(%rsp) = old rbp
    # 48(%rsp) = return address
    # 56(%rsp) = 1st stack arg (tmp)
    # 64(%rsp) = 2nd stack arg (A)
    # 72(%rsp) = 3rd stack arg (B)
    # 80(%rsp) = 4th stack arg (C)
    # 88(%rsp) = 5th stack arg (D)

    # Save args to callee-saved regs
    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    # Broadcast alpha, beta to ymm vectors
    vbroadcastsd %xmm0, %ymm2      # ymm2 = alpha_vec
    vbroadcastsd %xmm1, %ymm3      # ymm3 = beta_vec

    # Load pointers from stack (corrected offsets)
    movq 56(%rsp), %r8   # tmp
    movq 64(%rsp), %r9   # A
    movq 72(%rsp), %r10  # B
    movq 80(%rsp), %r11  # C
    movq 88(%rsp), %rax  # D

    # ============================================================
    # First kernel: tmp[i*nj + j] = sum_k alpha * A[i*nk+k] * B[k*nj+j]
    # Loop order: i -> k -> j (vectorized over j)
    # ============================================================
    xorq %rbp, %rbp       # i = 0
.L_loop_i1:
    cmpq %r12, %rbp
    jge .L_end_i1

    # Zero tmp row i (nj elements)
    movq %r8, %rdi        # tmp
    addq %rbp, %rdi
    imulq %r13, %rdi      # rdi = tmp + i*nj
    xorq %rax, %rax
    vxorps %ymm0, %ymm0, %ymm0
    movq %r13, %rcx
    shrq $4, %rcx
    jz .L_zero_rem1
.L_zero_vec1:
    vmovups %ymm0, (%rdi,%rax,8)
    vmovups %ymm0, 32(%rdi,%rax,8)
    addq $4, %rax
    decq %rcx
    jnz .L_zero_vec1
.L_zero_rem1:
    movq %r13, %rcx
    andq $3, %rcx
    jz .L_done_zero1
.L_zero_scalar1:
    movq $0, (%rdi,%rax,8)
    addq $1, %rax
    decq %rcx
    jnz .L_zero_scalar1
.L_done_zero1:

    # Loop over k
    xorq %rbx, %rbx       # k = 0
.L_loop_k1:
    cmpq %r14, %rbx
    jge .L_end_k1

    # Load A[i*nk + k] (scalar)
    movq %r9, %rsi        # A
    addq %rbp, %rsi
    imulq %r14, %rsi
    addq %rbx, %rsi
    movsd (%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4    # ymm4 = A_ik

    # Multiply by alpha: ymm4 = alpha * A_ik
    vmulpd %ymm2, %ymm4, %ymm4

    # B row k: B + k*nj
    movq %r10, %rsi       # B
    addq %rbx, %rsi
    imulq %r13, %rsi

    # tmp row i: tmp + i*nj
    movq %r8, %rdi
    addq %rbp, %rdi
    imulq %r13, %rdi

    # Vector loop over j (step 4)
    xorq %rax, %rax
    movq %r13, %rcx
    shrq $2, %rcx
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
    andq $3, %rcx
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
    addq $1, %rbx
    jmp .L_loop_k1
.L_end_k1:
    addq $1, %rbp
    jmp .L_loop_i1
.L_end_i1:

    # ============================================================
    # Second kernel: D[i*nl + j] = beta * D[i*nl + j] + sum_k tmp[i*nj+k] * C[k*nl+j]
    # Loop order: i -> k -> j (vectorized over j)
    # ============================================================
    xorq %rbp, %rbp       # i = 0
.L_loop_i2:
    cmpq %r12, %rbp
    jge .L_end_i2

    # Scale D row i by beta (nl elements)
    movq 88(%rsp), %rdi   # D (corrected offset)
    addq %rbp, %rdi
    imulq %r15, %rdi
    xorq %rax, %rax
    movq %r15, %rcx
    shrq $4, %rcx
    jz .L_scale_rem1
.L_scale_vec1:
    vmovupd (%rdi,%rax,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    addq $4, %rax
    decq %rcx
    jnz .L_scale_vec1
.L_scale_rem1:
    movq %r15, %rcx
    andq $3, %rcx
    jz .L_done_scale1
.L_scale_scalar1:
    movsd (%rdi,%rax,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    addq $1, %rax
    decq %rcx
    jnz .L_scale_scalar1
.L_done_scale1:

    # Loop over k (nj)
    xorq %rbx, %rbx       # k = 0
.L_loop_k2:
    cmpq %r13, %rbx
    jge .L_end_k2

    # Load tmp[i*nj + k]
    movq %r8, %rsi        # tmp
    addq %rbp, %rsi
    imulq %r13, %rsi
    addq %rbx, %rsi
    movsd (%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4    # ymm4 = tmp_ik

    # C row k: C + k*nl
    movq %r11, %rsi       # C
    addq %rbx, %rsi
    imulq %r15, %rsi

    # D row i
    movq 88(%rsp), %rdi   # D (corrected offset)
    addq %rbp, %rdi
    imulq %r15, %rdi

    # Vector loop over j (step 4)
    xorq %rax, %rax
    movq %r15, %rcx
    shrq $2, %rcx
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
    andq $3, %rcx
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
    addq $1, %rbx
    jmp .L_loop_k2
.L_end_k2:
    addq $1, %rbp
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
