.section .text
.globl mm3
.type mm3, @function

mm3:
    # Prologue: save callee-saved registers and set up frame pointer
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9                 # save E (passed in r9)

    # Save sizes into callee-saved registers
    mov %rdi, %r12           # ni
    mov %rsi, %r13           # nj
    mov %rdx, %r14           # nk
    mov %rcx, %r15           # nl
    mov %r8, %rbx            # nm

    # Stack layout relative to %rbp:
    #  16(%rbp): A
    #  24(%rbp): B
    #  32(%rbp): F
    #  40(%rbp): C
    #  48(%rbp): D
    #  56(%rbp): G
    # -48(%rbp): saved E

    # ============================================================
    # First multiplication: E = A * B
    #   M = ni (r12), N = nj (r13), K = nk (r14)
    #   A = 16(%rbp), B = 24(%rbp), E = -48(%rbp)
    # ============================================================
    mov %r12, %r10           # M -> i counter
    mov %r13, %rcx           # N
    mov %r14, %r8            # K
    mov 16(%rbp), %rsi       # A_base
    mov 24(%rbp), %rdx       # B_base
    mov -48(%rbp), %rdi      # E_base

    test %r10, %r10
    jz .mm1_done

.mm1_i_loop:
    xor %r11, %r11           # j = 0

    # Vectorized loop over j (step 4)
.mm1_vec_j_loop:
    lea 4(%r11), %r9         # r9 = j+4
    cmp %rcx, %r9
    jg .mm1_vec_j_end        # if j+4 > N, exit vectorized loop
    lea (%rdx,%r11,8), %r9   # B_col_base = B_base + j*8
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax           # k = 0

.mm1_k_loop:
    cmp %r8, %rax
    jge .mm1_k_end
    vmovsd (%rsi,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r9), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    lea (%r9,%rcx,8), %r9    # B_ptr += N*8
    inc %rax
    jmp .mm1_k_loop

.mm1_k_end:
    vmovupd %ymm0, (%rdi,%r11,8)
    add $4, %r11
    jmp .mm1_vec_j_loop

.mm1_vec_j_end:
    # Scalar remainder loop for j = (N & ~3) .. N-1
    mov %rcx, %r11
    and $-4, %r11            # j = round down to multiple of 4

.mm1_scalar_j_loop:
    cmp %rcx, %r11
    jge .mm1_j_done
    lea (%rdx,%r11,8), %r9   # B_ptr = B_base + j*8
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rax, %rax

.mm1_scalar_k_loop:
    cmp %r8, %rax
    jge .mm1_scalar_k_end
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%r9), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    lea (%r9,%rcx,8), %r9    # B_ptr += N*8
    inc %rax
    jmp .mm1_scalar_k_loop

.mm1_scalar_k_end:
    vmovsd %xmm0, (%rdi,%r11,8)
    inc %r11
    jmp .mm1_scalar_j_loop

.mm1_j_done:
    # Advance to next row of A and E
    lea (%rsi,%r8,8), %rsi   # A_row += K*8
    lea (%rdi,%rcx,8), %rdi  # E_row += N*8
    dec %r10
    jnz .mm1_i_loop

.mm1_done:

    # ============================================================
    # Second multiplication: F = C * D
    #   M = nj (r13), N = nl (r15), K = nm (rbx)
    #   C = 40(%rbp), D = 48(%rbp), F = 32(%rbp)
    # ============================================================
    mov %r13, %r10           # M
    mov %r15, %rcx           # N
    mov %rbx, %r8            # K
    mov 40(%rbp), %rsi       # C_base
    mov 48(%rbp), %rdx       # D_base
    mov 32(%rbp), %rdi       # F_base

    test %r10, %r10
    jz .mm2_done

.mm2_i_loop:
    xor %r11, %r11

.mm2_vec_j_loop:
    lea 4(%r11), %r9
    cmp %rcx, %r9
    jg .mm2_vec_j_end
    lea (%rdx,%r11,8), %r9
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax

.mm2_k_loop:
    cmp %r8, %rax
    jge .mm2_k_end
    vmovsd (%rsi,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r9), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    lea (%r9,%rcx,8), %r9
    inc %rax
    jmp .mm2_k_loop

.mm2_k_end:
    vmovupd %ymm0, (%rdi,%r11,8)
    add $4, %r11
    jmp .mm2_vec_j_loop

.mm2_vec_j_end:
    mov %rcx, %r11
    and $-4, %r11

.mm2_scalar_j_loop:
    cmp %rcx, %r11
    jge .mm2_j_done
    lea (%rdx,%r11,8), %r9
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rax, %rax

.mm2_scalar_k_loop:
    cmp %r8, %rax
    jge .mm2_scalar_k_end
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%r9), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    lea (%r9,%rcx,8), %r9
    inc %rax
    jmp .mm2_scalar_k_loop

.mm2_scalar_k_end:
    vmovsd %xmm0, (%rdi,%r11,8)
    inc %r11
    jmp .mm2_scalar_j_loop

.mm2_j_done:
    lea (%rsi,%r8,8), %rsi
    lea (%rdi,%rcx,8), %rdi
    dec %r10
    jnz .mm2_i_loop

.mm2_done:

    # ============================================================
    # Third multiplication: G = E * F
    #   M = ni (r12), N = nl (r15), K = nj (r13)
    #   E = -48(%rbp), F = 32(%rbp), G = 56(%rbp)
    # ============================================================
    mov %r12, %r10           # M
    mov %r15, %rcx           # N
    mov %r13, %r8            # K
    mov -48(%rbp), %rsi      # E_base
    mov 32(%rbp), %rdx       # F_base
    mov 56(%rbp), %rdi       # G_base

    test %r10, %r10
    jz .mm3_done

.mm3_i_loop:
    xor %r11, %r11

.mm3_vec_j_loop:
    lea 4(%r11), %r9
    cmp %rcx, %r9
    jg .mm3_vec_j_end
    lea (%rdx,%r11,8), %r9
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax

.mm3_k_loop:
    cmp %r8, %rax
    jge .mm3_k_end
    vmovsd (%rsi,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r9), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    lea (%r9,%rcx,8), %r9
    inc %rax
    jmp .mm3_k_loop

.mm3_k_end:
    vmovupd %ymm0, (%rdi,%r11,8)
    add $4, %r11
    jmp .mm3_vec_j_loop

.mm3_vec_j_end:
    mov %rcx, %r11
    and $-4, %r11

.mm3_scalar_j_loop:
    cmp %rcx, %r11
    jge .mm3_j_done
    lea (%rdx,%r11,8), %r9
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rax, %rax

.mm3_scalar_k_loop:
    cmp %r8, %rax
    jge .mm3_scalar_k_end
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%r9), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    lea (%r9,%rcx,8), %r9
    inc %rax
    jmp .mm3_scalar_k_loop

.mm3_scalar_k_end:
    vmovsd %xmm0, (%rdi,%r11,8)
    inc %r11
    jmp .mm3_scalar_j_loop

.mm3_j_done:
    lea (%rsi,%r8,8), %rsi
    lea (%rdi,%rcx,8), %rdi
    dec %r10
    jnz .mm3_i_loop

.mm3_done:

    # Epilogue: restore callee-saved registers and return
    pop %r9
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
