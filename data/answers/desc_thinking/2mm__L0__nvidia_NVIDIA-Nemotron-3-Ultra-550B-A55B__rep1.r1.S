.section .text
.globl mm2
.type mm2, @function

mm2:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save sizes (first four integer args)
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl

    # Load pointers from stack (arguments 7-11)
    # Stack layout relative to rbp:
    # 0(%rbp): old rbp
    # 8(%rbp): return address
    # 16(%rbp): tmp
    # 24(%rbp): A
    # 32(%rbp): B
    # 40(%rbp): C
    # 48(%rbp): D
    movq 24(%rbp), %rbx   # A
    movq 32(%rbp), %rcx   # B
    movq 16(%rbp), %r8    # tmp

    # Broadcast alpha (xmm0) and beta (xmm1) to YMM registers
    vbroadcastsd %xmm0, %ymm2   # alpha
    vbroadcastsd %xmm1, %ymm3   # beta

    # ============================================================
    # First kernel: tmp = alpha * A * B
    # tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    # We compute by rows of A: for each i, zero tmp_i, then for each k
    #   tmp_i += alpha * A[i,k] * B[k,:]
    # ============================================================
    xorq %r10, %r10            # i = 0
.L_i_loop:
    cmpq %r12, %r10
    jge .L_first_done

    # tmp_i = tmp + i * nj * 8
    movq %r8, %rdi
    movq %r10, %rax
    imulq %r13, %rax
    salq $3, %rax
    addq %rax, %rdi

    # Zero tmp_i (vectorized)
    vxorpd %ymm4, %ymm4, %ymm4
    xorq %rax, %rax
.L_zero_vec:
    cmpq %r13, %rax
    jge .L_zero_scalar
    leaq 4(%rax), %r9
    cmpq %r13, %r9
    jg .L_zero_scalar
    vmovupd %ymm4, (%rdi, %rax, 8)
    addq $4, %rax
    jmp .L_zero_vec
.L_zero_scalar:
    cmpq %r13, %rax
    jge .L_zero_done
    movq $0, (%rdi, %rax, 8)
    incq %rax
    jmp .L_zero_scalar
.L_zero_done:

    # A_i = A + i * nk * 8
    movq %rbx, %rsi
    movq %r10, %rax
    imulq %r14, %rax
    salq $3, %rax
    addq %rax, %rsi

    # Loop over k
    xorq %r11, %r11
.L_k_loop:
    cmpq %r14, %r11
    jge .L_k_done

    # a = alpha * A_i[k]
    vmovsd (%rsi, %r11, 8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4      # multiply by alpha
    vbroadcastsd %xmm4, %ymm4      # broadcast to YMM

    # B_k = B + k * nj * 8
    movq %rcx, %rdx
    movq %r11, %rax
    imulq %r13, %rax
    salq $3, %rax
    addq %rax, %rdx

    # Vectorized j loop (step 4)
    xorq %rax, %rax
.L_j_vec:
    cmpq %r13, %rax
    jge .L_j_vec_done
    leaq 4(%rax), %r9
    cmpq %r13, %r9
    jg .L_j_vec_done

    vmovupd (%rdx, %rax, 8), %ymm5      # load B_k[j:j+4]
    vmovupd (%rdi, %rax, 8), %ymm6      # load tmp_i[j:j+4]
    vfmadd231pd %ymm5, %ymm4, %ymm6     # tmp_i += a * B_k
    vmovupd %ymm6, (%rdi, %rax, 8)      # store

    addq $4, %rax
    jmp .L_j_vec

.L_j_vec_done:
    # Scalar remainder
.L_j_scalar:
    cmpq %r13, %rax
    jge .L_j_scalar_done

    vmovsd (%rdx, %rax, 8), %xmm5
    vmovsd (%rdi, %rax, 8), %xmm6
    vfmadd231sd %xmm5, %xmm4, %xmm6
    vmovsd %xmm6, (%rdi, %rax, 8)

    incq %rax
    jmp .L_j_scalar

.L_j_scalar_done:
    incq %r11
    jmp .L_k_loop

.L_k_done:
    incq %r10
    jmp .L_i_loop

.L_first_done:

    # ============================================================
    # Second kernel: D = beta * D + tmp * C
    # D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    # ============================================================
    # Load C and D pointers
    movq 40(%rbp), %rdx   # C
    movq 48(%rbp), %rsi   # D

    # --- Scale D by beta ---
    movq %r12, %rax
    imulq %r15, %rax               # total elements = ni * nl
    xorq %r10, %r10                # index
.L_scale_vec:
    cmpq %rax, %r10
    jge .L_scale_scalar
    leaq 4(%r10), %r11
    cmpq %rax, %r11
    jg .L_scale_scalar

    vmovupd (%rsi, %r10, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi, %r10, 8)

    addq $4, %r10
    jmp .L_scale_vec

.L_scale_scalar:
    cmpq %rax, %r10
    jge .L_scale_done
    vmovsd (%rsi, %r10, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rsi, %r10, 8)
    incq %r10
    jmp .L_scale_scalar

.L_scale_done:

    # --- Multiply tmp * C and accumulate into D ---
    # For each i: D_i += tmp_i * C (outer product over k)
    xorq %r10, %r10                # i = 0
.L_i_loop2:
    cmpq %r12, %r10
    jge .L_second_done

    # D_i = D + i * nl * 8
    movq %rsi, %rdi
    movq %r10, %rax
    imulq %r15, %rax
    salq $3, %rax
    addq %rax, %rdi

    # tmp_i = tmp + i * nj * 8
    movq 16(%rbp), %r8
    movq %r10, %rax
    imulq %r13, %rax
    salq $3, %rax
    addq %rax, %r8

    xorq %r11, %r11                # k = 0
.L_k_loop2:
    cmpq %r13, %r11
    jge .L_k_done2

    # t = tmp_i[k]
    vmovsd (%r8, %r11, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # C_k = C + k * nl * 8
    movq 40(%rbp), %rdx
    movq %r11, %rax
    imulq %r15, %rax
    salq $3, %rax
    addq %rax, %rdx

    # Vectorized j loop over nl (step 4)
    xorq %rax, %rax
.L_j_vec2:
    cmpq %r15, %rax
    jge .L_j_vec_done2
    leaq 4(%rax), %r9
    cmpq %r15, %r9
    jg .L_j_vec_done2

    vmovupd (%rdx, %rax, 8), %ymm5
    vmovupd (%rdi, %rax, 8), %ymm6
    vfmadd231pd %ymm5, %ymm4, %ymm6
    vmovupd %ymm6, (%rdi, %rax, 8)

    addq $4, %rax
    jmp .L_j_vec2

.L_j_vec_done2:
    # Scalar remainder
.L_j_scalar2:
    cmpq %r15, %rax
    jge .L_j_scalar_done2

    vmovsd (%rdx, %rax, 8), %xmm5
    vmovsd (%rdi, %rax, 8), %xmm6
    vfmadd231sd %xmm5, %xmm4, %xmm6
    vmovsd %xmm6, (%rdi, %rax, 8)

    incq %rax
    jmp .L_j_scalar2

.L_j_scalar_done2:
    incq %r11
    jmp .L_k_loop2

.L_k_done2:
    incq %r10
    jmp .L_i_loop2

.L_second_done:

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
