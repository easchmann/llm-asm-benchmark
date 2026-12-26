.text
.globl mm3
.type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Save loop counters
    mov %rdi, %rbx      # ni
    mov %rsi, %r12      # nj
    mov %rdx, %r13      # nk
    mov %rcx, %r14      # nl
    mov %r8, %r15       # nm

    # Store pointer arguments on stack (below saved registers)
    mov %r9, -48(%rbp)   # E
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)  # A
    mov 24(%rbp), %rax
    mov %rax, -64(%rbp)  # B
    mov 32(%rbp), %rax
    mov %rax, -72(%rbp)  # F
    mov 40(%rbp), %rax
    mov %rax, -80(%rbp)  # C
    mov 48(%rbp), %rax
    mov %rax, -88(%rbp)  # D
    mov 56(%rbp), %rax
    mov %rax, -96(%rbp)  # G

    # ------------------------------------------------------------
    # Compute E = A * B   (ni x nk) * (nk x nj) = ni x nj
    # ------------------------------------------------------------
    xor %r8d, %r8d          # i = 0
.L_e_i:
    cmp %r8, %rbx
    jge .L_e_done

    # rdi = &E[i][0]
    mov %r8, %rax
    imul %r12, %rax
    mov -48(%rbp), %r11
    lea (%r11,%rax,8), %rdi

    # zero E row
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r10d, %r10d
.L_e_zero_j:
    cmp %r10, %r12
    jge .L_e_zero_done
    vmovsd %xmm0, (%rdi,%r10,8)
    inc %r10
    jmp .L_e_zero_j
.L_e_zero_done:

    # k loop
    xor %r9d, %r9d          # k = 0
.L_e_k:
    cmp %r9, %r13
    jge .L_e_k_done

    # load a = A[i][k]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    mov -56(%rbp), %r11
    vmovsd (%r11,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # j loop (vector 4 doubles)
    xor %r10d, %r10d
.L_e_k_j:
    lea 4(%r10), %rax
    cmp %rax, %r12
    jg .L_e_k_j_tail

    # B[k][j] address
    mov %r9, %rcx
    imul %r12, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -64(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r10,8)
    add $4, %r10
    jmp .L_e_k_j

.L_e_k_j_tail:
    cmp %r10, %r12
    jge .L_e_k_j_finish
    mov %r9, %rcx
    imul %r12, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -64(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)
    inc %r10
    jmp .L_e_k_j_tail

.L_e_k_j_finish:
    inc %r9
    jmp .L_e_k

.L_e_k_done:
    inc %r8
    jmp .L_e_i
.L_e_done:

    # ------------------------------------------------------------
    # Compute F = C * D   (nj x nm) * (nm x nl) = nj x nl
    # ------------------------------------------------------------
    xor %r8d, %r8d          # i = 0
.L_f_i:
    cmp %r8, %r12           # i < nj
    jge .L_f_done

    # rdi = &F[i][0]
    mov %r8, %rax
    imul %r14, %rax         # i * nl
    mov -72(%rbp), %r11
    lea (%r11,%rax,8), %rdi

    # zero F row
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r10d, %r10d
.L_f_zero_j:
    cmp %r10, %r14
    jge .L_f_zero_done
    vmovsd %xmm0, (%rdi,%r10,8)
    inc %r10
    jmp .L_f_zero_j
.L_f_zero_done:

    # k loop
    xor %r9d, %r9d          # k = 0
.L_f_k:
    cmp %r9, %r15           # k < nm
    jge .L_f_k_done

    # load a = C[i][k]
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -80(%rbp), %r11
    vmovsd (%r11,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # j loop (vector 4)
    xor %r10d, %r10d
.L_f_k_j:
    lea 4(%r10), %rax
    cmp %rax, %r14
    jg .L_f_k_j_tail

    # D[k][j]
    mov %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -88(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r10,8)
    add $4, %r10
    jmp .L_f_k_j

.L_f_k_j_tail:
    cmp %r10, %r14
    jge .L_f_k_j_finish
    mov %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -88(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)
    inc %r10
    jmp .L_f_k_j_tail

.L_f_k_j_finish:
    inc %r9
    jmp .L_f_k

.L_f_k_done:
    inc %r8
    jmp .L_f_i
.L_f_done:

    # ------------------------------------------------------------
    # Compute G = E * F   (ni x nj) * (nj x nl) = ni x nl
    # ------------------------------------------------------------
    xor %r8d, %r8d          # i = 0
.L_g_i:
    cmp %r8, %rbx
    jge .L_g_done

    # rdi = &G[i][0]
    mov %r8, %rax
    imul %r14, %rax         # i * nl
    mov -96(%rbp), %r11
    lea (%r11,%rax,8), %rdi

    # zero G row
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r10d, %r10d
.L_g_zero_j:
    cmp %r10, %r14
    jge .L_g_zero_done
    vmovsd %xmm0, (%rdi,%r10,8)
    inc %r10
    jmp .L_g_zero_j
.L_g_zero_done:

    # k loop (over nj)
    xor %r9d, %r9d          # k = 0
.L_g_k:
    cmp %r9, %r12           # k < nj
    jge .L_g_k_done

    # load a = E[i][k]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    mov -48(%rbp), %r11
    vmovsd (%r11,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # j loop (vector 4)
    xor %r10d, %r10d
.L_g_k_j:
    lea 4(%r10), %rax
    cmp %rax, %r14
    jg .L_g_k_j_tail

    # F[k][j]
    mov %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -72(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r10,8)
    add $4, %r10
    jmp .L_g_k_j

.L_g_k_j_tail:
    cmp %r10, %r14
    jge .L_g_k_j_finish
    mov %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -72(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)
    inc %r10
    jmp .L_g_k_j_tail

.L_g_k_j_finish:
    inc %r9
    jmp .L_g_k

.L_g_k_done:
    inc %r8
    jmp .L_g_i
.L_g_done:

    # Epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
