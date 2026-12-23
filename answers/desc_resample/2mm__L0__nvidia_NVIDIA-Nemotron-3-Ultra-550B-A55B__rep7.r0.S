.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load stack arguments (B, C, D) - after 6 pushes, offsets are 56, 64, 72
    mov 56(%rsp), %r10      # B
    mov 64(%rsp), %r11      # C
    mov 72(%rsp), %r12      # D

    # Register assignment:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D
    # r15 = nl (saved from rcx)
    mov %rcx, %r15

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1       # ymm1 = beta

    # ------------------------------------------------------------
    # First multiplication: tmp = alpha * A * B
    # ------------------------------------------------------------
    xor %rbx, %rbx                  # i = 0
.loop_i1:
    cmp %rdi, %rbx
    jge .done_i1

    # Zero tmp row i: tmp_row = r8 + i * nj * 8
    mov %rbx, %rax
    imul %rsi, %rax                 # rax = i * nj
    lea (%r8, %rax, 8), %rcx        # rcx = tmp_row base

    vxorpd %ymm2, %ymm2, %ymm2      # zero vector
    xor %r14, %r14                  # j = 0
.vec_zero_loop1:
    lea 4(%r14), %rax
    cmp %rsi, %rax
    jg .scalar_zero_loop1
    vmovupd %ymm2, (%rcx, %r14, 8)
    add $4, %r14
    jmp .vec_zero_loop1
.scalar_zero_loop1:
    cmp %rsi, %r14
    jge .zero_done1
    vmovsd %xmm2, (%rcx, %r14, 8)
    inc %r14
    jmp .scalar_zero_loop1
.zero_done1:

    # Compute A_row_base = r9 + i * nk * 8
    mov %rbx, %rax
    imul %rdx, %rax                 # rax = i * nk
    lea (%r9, %rax, 8), %rbp        # rbp = A_row_base

    # k loop
    xor %r13, %r13                  # k = 0
.loop_k1:
    cmp %rdx, %r13
    jge .done_k1

    # Load a = alpha * A_row[k]
    vmovsd (%rbp, %r13, 8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3      # multiply by alpha
    vbroadcastsd %xmm3, %ymm3       # ymm3 = a (4 copies)

    # Compute B_row_base = r10 + k * nj * 8 (use r11 as temporary, C not needed yet)
    mov %r13, %rax
    imul %rsi, %rax                 # rax = k * nj
    lea (%r10, %rax, 8), %r11       # r11 = B_row_base

    # Vectorized j loop: tmp_row[j] += a * B_row[j]
    xor %r14, %r14                  # j = 0
.vec_j_loop1:
    lea 4(%r14), %rax
    cmp %rsi, %rax
    jg .scalar_j_loop1
    vmovupd (%r11, %r14, 8), %ymm4  # load B vector
    vmulpd %ymm3, %ymm4, %ymm4      # multiply by a
    vmovupd (%rcx, %r14, 8), %ymm5  # load tmp vector
    vaddpd %ymm4, %ymm5, %ymm5      # accumulate
    vmovupd %ymm5, (%rcx, %r14, 8)  # store back
    add $4, %r14
    jmp .vec_j_loop1
.scalar_j_loop1:
    cmp %rsi, %r14
    jge .done_j_loop1
    vmovsd (%r11, %r14, 8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd (%rcx, %r14, 8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx, %r14, 8)
    inc %r14
    jmp .scalar_j_loop1
.done_j_loop1:

    inc %r13
    jmp .loop_k1
.done_k1:

    inc %rbx
    jmp .loop_i1
.done_i1:

    # ------------------------------------------------------------
    # Second multiplication: D = beta * D + tmp * C
    # ------------------------------------------------------------
    # Reload C pointer (r11 was overwritten)
    mov 64(%rsp), %r11              # C

    xor %rbx, %rbx                  # i = 0
.loop_i2:
    cmp %rdi, %rbx
    jge .done_i2

    # Compute D_row_base = r12 + i * nl * 8
    mov %rbx, %rax
    imul %r15, %rax                 # rax = i * nl
    lea (%r12, %rax, 8), %rcx       # rcx = D_row_base

    # Scale D_row by beta
    xor %r14, %r14                  # j = 0
.vec_scale_loop:
    lea 4(%r14), %rax
    cmp %r15, %rax
    jg .scalar_scale_loop
    vmovupd (%rcx, %r14, 8), %ymm4
    vmulpd %ymm1, %ymm4, %ymm4      # multiply by beta
    vmovupd %ymm4, (%rcx, %r14, 8)
    add $4, %r14
    jmp .vec_scale_loop
.scalar_scale_loop:
    cmp %r15, %r14
    jge .scale_done
    vmovsd (%rcx, %r14, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx, %r14, 8)
    inc %r14
    jmp .scalar_scale_loop
.scale_done:

    # Compute tmp_row_base = r8 + i * nj * 8
    mov %rbx, %rax
    imul %rsi, %rax                 # rax = i * nj
    lea (%r8, %rax, 8), %rbp        # rbp = tmp_row_base

    # k loop over nj
    xor %r13, %r13                  # k = 0
.loop_k2:
    cmp %rsi, %r13
    jge .done_k2

    # Load t = tmp_row[k]
    vmovsd (%rbp, %r13, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3       # ymm3 = t

    # Compute C_row_base = r11 + k * nl * 8 (in rax)
    mov %r13, %rax
    imul %r15, %rax                 # rax = k * nl
    lea (%r11, %rax, 8), %rax       # rax = C_row_base

    # Vectorized j loop: D_row[j] += t * C_row[j]
    xor %r14, %r14                  # j = 0
.vec_j_loop2:
    lea 4(%r14), %rdx
    cmp %r15, %rdx
    jg .scalar_j_loop2
    vmovupd (%rax, %r14, 8), %ymm4  # load C vector
    vmulpd %ymm3, %ymm4, %ymm4      # multiply by t
    vmovupd (%rcx, %r14, 8), %ymm5  # load D vector
    vaddpd %ymm4, %ymm5, %ymm5      # accumulate
    vmovupd %ymm5, (%rcx, %r14, 8)  # store back
    add $4, %r14
    jmp .vec_j_loop2
.scalar_j_loop2:
    cmp %r15, %r14
    jge .done_j_loop2
    vmovsd (%rax, %r14, 8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd (%rcx, %r14, 8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx, %r14, 8)
    inc %r14
    jmp .scalar_j_loop2
.done_j_loop2:

    inc %r13
    jmp .loop_k2
.done_k2:

    inc %rbx
    jmp .loop_i2
.done_i2:

    # Clean up
    vzeroupper

    # Epilogue: restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
