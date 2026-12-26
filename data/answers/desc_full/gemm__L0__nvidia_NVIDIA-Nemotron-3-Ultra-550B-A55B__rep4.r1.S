.section .text
.global gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    # RDI=ni, RSI=nj, RDX=nk, RCX=C, R8=A, R9=B, XMM0=alpha, XMM1=beta
    movq %rdi, %rbp      # ni
    movq %rsi, %r12      # nj
    movq %rdx, %rbx      # nk
    movq %rcx, %r13      # C_base
    movq %r8, %r14       # A_base
    movq %r9, %r15       # B_base
    vmovapd %xmm0, %xmm6  # alpha (scalar)
    vmovapd %xmm1, %xmm7  # beta (scalar)

    # Broadcast alpha and beta to YMM registers for vector ops
    vbroadcastsd %xmm6, %ymm2  # ymm2 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm7, %ymm3  # ymm3 = [beta, beta, beta, beta]

    # Precompute strides (in bytes)
    movq %r12, %rax
    salq $3, %rax        # rax = nj * 8 (C_row_stride, B_row_stride)
    movq %rbx, %rcx
    salq $3, %rcx        # rcx = nk * 8 (A_row_stride)

    # Vector loop limit for nj (largest multiple of 4 <= nj)
    movq %r12, %rdx
    andq $-4, %rdx       # rdx = nj_vec_limit

    # Initialize row pointers for first row (i=0)
    movq %r13, %r10      # C_row = C_base
    movq %r14, %r11      # A_row = A_base
    xorq %rdi, %rdi      # i = 0

.L_outer_loop:
    # --- Scale C_row by beta ---
    xorq %rsi, %rsi      # j = 0
.L_scale_vec:
    cmpq %rdx, %rsi
    jge .L_scale_rem
    vmovupd (%r10,%rsi,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rsi,8)
    addq $4, %rsi
    jmp .L_scale_vec

.L_scale_rem:
    cmpq %r12, %rsi
    jge .L_k_loop_start
    vmovsd (%r10,%rsi,8), %xmm0
    mulsd %xmm7, %xmm0
    vmovsd %xmm0, (%r10,%rsi,8)
    incq %rsi
    jmp .L_scale_rem

    # --- K-loop (nk) ---
.L_k_loop_start:
    movq %r15, %r8       # B_row = B_base
    xorq %r9, %r9        # k = 0

.L_k_loop:
    # Load A[i, k] and compute alpha * A_ik
    vmovsd (%r11,%r9,8), %xmm4
    mulsd %xmm6, %xmm4           # xmm4 = alpha * A_ik
    vbroadcastsd %xmm4, %ymm4    # ymm4 = [alpha*A_ik] x 4

    # --- Vectorized J-loop (step 4) ---
    xorq %rsi, %rsi      # j = 0
.L_j_vec_loop:
    cmpq %rdx, %rsi
    jge .L_j_rem_loop
    vmovupd (%r8,%rsi,8), %ymm1     # Load B[k, j:j+4]
    vmovupd (%r10,%rsi,8), %ymm0    # Load C[i, j:j+4]
    vmulpd %ymm4, %ymm1, %ymm5      # ymm5 = alpha*A_ik * B
    vaddpd %ymm5, %ymm0, %ymm0      # ymm0 = C + alpha*A_ik*B
    vmovupd %ymm0, (%r10,%rsi,8)    # Store C[i, j:j+4]
    addq $4, %rsi
    jmp .L_j_vec_loop

    # --- Remainder J-loop (scalar) ---
.L_j_rem_loop:
    cmpq %r12, %rsi
    jge .L_k_loop_cont
    vmovsd (%r10,%rsi,8), %xmm0     # C[i, j]
    vmovsd (%r8,%rsi,8), %xmm1      # B[k, j]
    mulsd %xmm4, %xmm1              # xmm1 = alpha*A_ik * B[k, j]
    addsd %xmm1, %xmm0
    vmovsd %xmm0, (%r10,%rsi,8)     # Store C[i, j]
    incq %rsi
    jmp .L_j_rem_loop

.L_k_loop_cont:
    addq %rax, %r8       # B_row += nj*8
    incq %r9
    cmpq %rbx, %r9
    jl .L_k_loop

    # --- Next row i ---
.L_outer_loop_cont:
    addq %rax, %r10      # C_row += nj*8
    addq %rcx, %r11      # A_row += nk*8
    incq %rdi
    cmpq %rbp, %rdi
    jl .L_outer_loop

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size gemm, .-gemm
