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

    # Pointers from registers (5th and 6th integer args)
    movq %r8, %r10     # tmp
    movq %r9, %r11     # A
    # B, C, D on stack: after prologue, stack args at 16(%rbp), 24(%rbp), 32(%rbp)
    movq 16(%rbp), %r8 # B
    movq 24(%rbp), %r9 # C
    movq 32(%rbp), %rbx # D

    # Broadcast alpha (xmm0) and beta (xmm1) to YMM registers
    vbroadcastsd %xmm0, %ymm2   # alpha
    vbroadcastsd %xmm1, %ymm3   # beta

    # ============================================================
    # First kernel: tmp = alpha * A * B
    # tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    # Registers:
    #   r12=ni, r13=nj, r14=nk
    #   r10=tmp, r11=A, r8=B
    #   rax=i, rdi=tmp_i, rsi=A_i, rdx=k, r9=B_k, rcx=j
    #   r15 = nj_vec (nj & ~3)  [saved nl at -8(%rsp)]
    # ============================================================

    # Save nl (r15) to stack (red zone) and compute nj_vec in r15
    movq %r15, -8(%rsp)
    movq %r13, %r15
    andq $-4, %r15                # r15 = nj & ~3

    xorq %rax, %rax               # i = 0
.L_i_loop1:
    cmpq %r12, %rax
    jge .L_first_done

    # tmp_i = tmp + i * nj * 8
    movq %r10, %rdi
    movq %rax, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    addq %rcx, %rdi               # rdi = tmp_i

    # Zero tmp_i (vectorized using r15 as limit)
    vxorpd %ymm4, %ymm4, %ymm4
    xorq %rcx, %rcx               # j = 0
.L_zero_vec:
    cmpq %r15, %rcx
    jge .L_zero_scalar
    vmovupd %ymm4, (%rdi, %rcx, 8)
    addq $4, %rcx
    jmp .L_zero_vec
.L_zero_scalar:
    cmpq %r13, %rcx
    jge .L_zero_done
    movq $0, (%rdi, %rcx, 8)
    incq %rcx
    jmp .L_zero_scalar
.L_zero_done:

    # A_i = A + i * nk * 8
    movq %r11, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    shlq $3, %rcx
    addq %rcx, %rsi               # rsi = A_i

    # Loop over k
    xorq %rdx, %rdx               # k = 0
.L_k_loop1:
    cmpq %r14, %rdx
    jge .L_k_done1

    # a = alpha * A_i[k]
    vmovsd (%rsi, %rdx, 8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4    # multiply by alpha
    vbroadcastsd %xmm4, %ymm4     # broadcast to YMM

    # B_k = B + k * nj * 8
    movq %r8, %r9                 # B base
    movq %rdx, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    addq %rcx, %r9                # r9 = B_k

    # Vectorized j loop (step 4) using r15 as limit
    xorq %rcx, %rcx               # j = 0
.L_j_vec1:
    cmpq %r15, %rcx
    jge .L_j_vec_done1

    vmovupd (%r9, %rcx, 8), %ymm5      # load B_k[j:j+4]
    vmovupd (%rdi, %rcx, 8), %ymm6      # load tmp_i[j:j+4]
    vfmadd231pd %ymm4, %ymm5, %ymm6     # tmp_i += alpha*A_ik * B_k
    vmovupd %ymm6, (%rdi, %rcx, 8)      # store tmp_i

    addq $4, %rcx
    jmp .L_j_vec1
.L_j_vec_done1:
    # Scalar cleanup for j
    cmpq %r13, %rcx
    jge .L_j_done1
.L_j_scalar1:
    vmovsd (%r9, %rcx, 8), %xmm5
    vmovsd (%rdi, %rcx, 8), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm6
    vmovsd %xmm6, (%rdi, %rcx, 8)
    incq %rcx
    cmpq %r13, %rcx
    jl .L_j_scalar1
.L_j_done1:

    incq %rdx
    jmp .L_k_loop1
.L_k_done1:

    incq %rax
    jmp .L_i_loop1
.L_first_done:

    # Restore nl from stack
    movq -8(%rsp), %r15

    # Reload C pointer (was overwritten in first kernel)
    movq 24(%rbp), %r9   # C

    # ============================================================
    # Second kernel: D = beta * D + tmp * C
    # D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    # Registers:
    #   r12=ni, r13=nj, r15=nl
    #   r10=tmp, r9=C, rbx=D
    #   rax=i, rdi=D_i, rsi=tmp_i, rdx=k, rcx=C_k, r11=j
    #   r14 = nl_vec (nl & ~3)  [nk no longer needed]
    # ============================================================

    # Compute nl_vec in r14 (nk is dead)
    movq %r15, %r14
    andq $-4, %r14                # r14 = nl & ~3

    xorq %rax, %rax               # i = 0
.L_i_loop2:
    cmpq %r12, %rax
    jge .L_second_done

    # D_i = D + i * nl * 8
    movq %rbx, %rdi
    movq %rax, %rcx
    imulq %r15, %rcx
    shlq $3, %rcx
    addq %rcx, %rdi               # rdi = D_i

    # tmp_i = tmp + i * nj * 8
    movq %r10, %rsi
    movq %rax, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    addq %rcx, %rsi               # rsi = tmp_i

    # Scale D_i by beta (vectorized using r14 as limit)
    xorq %rcx, %rcx               # j = 0
.L_scale_vec:
    cmpq %r14, %rcx
    jge .L_scale_scalar
    vmovupd (%rdi, %rcx, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4    # beta * D_i
    vmovupd %ymm4, (%rdi, %rcx, 8)
    addq $4, %rcx
    jmp .L_scale_vec
.L_scale_scalar:
    cmpq %r15, %rcx
    jge .L_scale_done
    vmovsd (%rdi, %rcx, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi, %rcx, 8)
    incq %rcx
    jmp .L_scale_scalar
.L_scale_done:

    # Loop over k
    xorq %rdx, %rdx               # k = 0
.L_k_loop2:
    cmpq %r13, %rdx
    jge .L_k_done2

    # tmp_ik = tmp_i[k]
    vmovsd (%rsi, %rdx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4     # broadcast to YMM

    # C_k = C + k * nl * 8
    movq %r9, %rcx                # C base
    movq %rdx, %r11
    imulq %r15, %r11
    shlq $3, %r11
    addq %r11, %rcx               # rcx = C_k

    # Vectorized j loop (step 4) using r14 as limit
    xorq %r11, %r11               # j = 0
.L_j_vec2:
    cmpq %r14, %r11
    jge .L_j_vec_done2

    vmovupd (%rcx, %r11, 8), %ymm5      # load C_k[j:j+4]
    vmovupd (%rdi, %r11, 8), %ymm6      # load D_i[j:j+4]
    vfmadd231pd %ymm4, %ymm5, %ymm6     # D_i += tmp_ik * C_k
    vmovupd %ymm6, (%rdi, %r11, 8)      # store D_i

    addq $4, %r11
    jmp .L_j_vec2
.L_j_vec_done2:
    # Scalar cleanup for j
    cmpq %r15, %r11
    jge .L_j_done2
.L_j_scalar2:
    vmovsd (%rcx, %r11, 8), %xmm5
    vmovsd (%rdi, %r11, 8), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm6
    vmovsd %xmm6, (%rdi, %r11, 8)
    incq %r11
    cmpq %r15, %r11
    jl .L_j_scalar2
.L_j_done2:

    incq %rdx
    jmp .L_k_loop2
.L_k_done2:

    incq %rax
    jmp .L_i_loop2
.L_second_done:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
