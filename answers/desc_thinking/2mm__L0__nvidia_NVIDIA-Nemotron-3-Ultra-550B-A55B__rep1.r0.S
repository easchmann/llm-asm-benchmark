.section .text
.global mm2
.type mm2, @function

mm2:
    # Prologue: save callee-saved registers and set up frame pointer
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Save sizes (first four integer args)
    mov r12, rdi    # ni
    mov r13, rsi    # nj
    mov r14, rdx    # nk
    mov r15, rcx    # nl

    # Load pointers from stack (arguments 7-11)
    # Stack layout relative to rbp:
    # rbp+8: return address
    # rbp+16: tmp
    # rbp+24: A
    # rbp+32: B
    # rbp+40: C
    # rbp+48: D
    mov rbx, [rbp+24]   # A
    mov rcx, [rbp+32]   # B
    mov r8,  [rbp+16]   # tmp

    # Broadcast alpha (xmm0) and beta (xmm1) to YMM registers
    vbroadcastsd ymm2, xmm0   # alpha
    vbroadcastsd ymm3, xmm1   # beta

    # ============================================================
    # First kernel: tmp = alpha * A * B
    # tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    # We compute by rows of A: for each i, zero tmp_i, then for each k
    #   tmp_i += alpha * A[i,k] * B[k,:]
    # ============================================================
    xor r10, r10            # i = 0
.L_i_loop:
    cmp r10, r12
    jge .L_first_done

    # tmp_i = tmp + i * nj * 8
    mov rdi, r8
    mov rax, r10
    imul rax, r13
    shl rax, 3
    add rdi, rax

    # Zero tmp_i (vectorized)
    vxorpd ymm4, ymm4, ymm4
    xor rax, rax
.L_zero_vec:
    cmp rax, r13
    jge .L_zero_scalar
    lea r9, [rax+4]
    cmp r9, r13
    jg .L_zero_scalar
    vmovupd [rdi + rax*8], ymm4
    add rax, 4
    jmp .L_zero_vec
.L_zero_scalar:
    cmp rax, r13
    jge .L_zero_done
    mov qword [rdi + rax*8], 0
    inc rax
    jmp .L_zero_scalar
.L_zero_done:

    # A_i = A + i * nk * 8
    mov rsi, rbx
    mov rax, r10
    imul rax, r14
    shl rax, 3
    add rsi, rax

    # Loop over k
    xor r11, r11
.L_k_loop:
    cmp r11, r14
    jge .L_k_done

    # a = alpha * A_i[k]
    vmovsd xmm4, [rsi + r11*8]
    vmulsd xmm4, xmm4, xmm0      # multiply by alpha
    vbroadcastsd ymm4, xmm4      # broadcast to YMM

    # B_k = B + k * nj * 8
    mov rdx, rcx
    mov rax, r11
    imul rax, r13
    shl rax, 3
    add rdx, rax

    # Vectorized j loop (step 4)
    xor rax, rax
.L_j_vec:
    cmp rax, r13
    jge .L_j_vec_done
    lea r9, [rax+4]
    cmp r9, r13
    jg .L_j_vec_done

    vmovupd ymm5, [rdx + rax*8]      # load B_k[j:j+4]
    vmovupd ymm6, [rdi + rax*8]      # load tmp_i[j:j+4]
    vfmadd231pd ymm6, ymm4, ymm5     # tmp_i += a * B_k
    vmovupd [rdi + rax*8], ymm6      # store

    add rax, 4
    jmp .L_j_vec

.L_j_vec_done:
    # Scalar remainder
.L_j_scalar:
    cmp rax, r13
    jge .L_j_scalar_done

    vmovsd xmm5, [rdx + rax*8]
    vmovsd xmm6, [rdi + rax*8]
    vfmadd231sd xmm6, xmm4, xmm5
    vmovsd [rdi + rax*8], xmm6

    inc rax
    jmp .L_j_scalar

.L_j_scalar_done:
    inc r11
    jmp .L_k_loop

.L_k_done:
    inc r10
    jmp .L_i_loop

.L_first_done:

    # ============================================================
    # Second kernel: D = beta * D + tmp * C
    # D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    # ============================================================
    # Load C and D pointers
    mov rdx, [rbp+40]   # C
    mov rsi, [rbp+48]   # D

    # --- Scale D by beta ---
    mov rax, r12
    imul rax, r15               # total elements = ni * nl
    xor r10, r10                # index
.L_scale_vec:
    cmp r10, rax
    jge .L_scale_scalar
    lea r11, [r10+4]
    cmp r11, rax
    jg .L_scale_scalar

    vmovupd ymm4, [rsi + r10*8]
    vmulpd ymm4, ymm4, ymm3
    vmovupd [rsi + r10*8], ymm4

    add r10, 4
    jmp .L_scale_vec

.L_scale_scalar:
    cmp r10, rax
    jge .L_scale_done
    vmovsd xmm4, [rsi + r10*8]
    vmulsd xmm4, xmm4, xmm1
    vmovsd [rsi + r10*8], xmm4
    inc r10
    jmp .L_scale_scalar

.L_scale_done:

    # --- Multiply tmp * C and accumulate into D ---
    # For each i: D_i += tmp_i * C (outer product over k)
    xor r10, r10                # i = 0
.L_i_loop2:
    cmp r10, r12
    jge .L_second_done

    # D_i = D + i * nl * 8
    mov rdi, rsi
    mov rax, r10
    imul rax, r15
    shl rax, 3
    add rdi, rax

    # tmp_i = tmp + i * nj * 8
    mov r8, [rbp+16]
    mov rax, r10
    imul rax, r13
    shl rax, 3
    add r8, rax

    xor r11, r11                # k = 0
.L_k_loop2:
    cmp r11, r13
    jge .L_k_done2

    # t = tmp_i[k]
    vmovsd xmm4, [r8 + r11*8]
    vbroadcastsd ymm4, xmm4

    # C_k = C + k * nl * 8
    mov rdx, [rbp+40]
    mov rax, r11
    imul rax, r15
    shl rax, 3
    add rdx, rax

    # Vectorized j loop over nl (step 4)
    xor rax, rax
.L_j_vec2:
    cmp rax, r15
    jge .L_j_vec_done2
    lea r9, [rax+4]
    cmp r9, r15
    jg .L_j_vec_done2

    vmovupd ymm5, [rdx + rax*8]
    vmovupd ymm6, [rdi + rax*8]
    vfmadd231pd ymm6, ymm4, ymm5
    vmovupd [rdi + rax*8], ymm6

    add rax, 4
    jmp .L_j_vec2

.L_j_vec_done2:
    # Scalar remainder
.L_j_scalar2:
    cmp rax, r15
    jge .L_j_scalar_done2

    vmovsd xmm5, [rdx + rax*8]
    vmovsd xmm6, [rdi + rax*8]
    vfmadd231sd xmm6, xmm4, xmm5
    vmovsd [rdi + rax*8], xmm6

    inc rax
    jmp .L_j_scalar2

.L_j_scalar_done2:
    inc r11
    jmp .L_k_loop2

.L_k_done2:
    inc r10
    jmp .L_i_loop2

.L_second_done:

    # Epilogue
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size mm2, .-mm2
