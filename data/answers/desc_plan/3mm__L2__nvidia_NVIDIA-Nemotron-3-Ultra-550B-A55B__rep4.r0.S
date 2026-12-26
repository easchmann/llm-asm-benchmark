.section .text
.globl mm3
.type mm3, @function
mm3:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # ------------------------------------------------------------
    # Save size arguments to callee-saved registers
    # ------------------------------------------------------------
    mov %rdi, %rbx        # ni
    mov %rsi, %rbp        # nj
    mov %rdx, %r12        # nk
    mov %rcx, %r13        # nl
    mov %r8,  %r14        # nm
    mov %r9,  %r15        # E (base pointer)

    # ------------------------------------------------------------
    # Reserve 40 bytes of scratch space (keeps stack 16-byte aligned)
    # Scratch layout: [RSP] = k_offset (8 bytes), rest unused
    # ------------------------------------------------------------
    sub $40, %rsp

    # ------------------------------------------------------------
    # Stack arguments (after prologue pushes + sub):
    #   96(%rsp)  = A
    #  104(%rsp)  = B
    #  112(%rsp)  = F
    #  120(%rsp)  = C
    #  128(%rsp)  = D
    #  136(%rsp)  = G
    # ------------------------------------------------------------

    # Zero vector for initialising matrices
    vxorpd %ymm4, %ymm4, %ymm4

    # ============================================================
    # Phase 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    # Zero E
    xor %rdi, %rdi                # i = 0
.L_zero_E_i:
    cmp %rbx, %rdi                # ni
    jge .L_zero_E_done
    mov %rdi, %r9
    imul %rbp, %r9                # i * nj
    shl $3, %r9                   # *8
    add %r15, %r9                 # out_row = E + i*stride_out
    xor %r8, %r8                  # j = 0
.L_zero_E_j_vec:
    mov %rbp, %rax
    sub $4, %rax
    cmp %r8, %rax
    jl .L_zero_E_j_scalar
    mov %r8, %rax
    shl $3, %rax
    vmovupd %ymm4, (%r9,%rax)
    add $4, %r8
    jmp .L_zero_E_j_vec
.L_zero_E_j_scalar:
    cmp %rbp, %r8
    jge .L_zero_E_i_next
    mov %r8, %rax
    shl $3, %rax
    vmovsd %xmm4, (%r9,%rax)
    inc %r8
    jmp .L_zero_E_j_scalar
.L_zero_E_i_next:
    inc %rdi
    jmp .L_zero_E_i
.L_zero_E_done:

    # Main multiplication E = A * B
    mov 96(%rsp), %rax            # A (left_base)
    mov 104(%rsp), %rcx           # B (right_base)
    mov %r12, %rdx                # stride_left = nk*8
    shl $3, %rdx

    xor %rsi, %rsi                # k = 0
.L_phase1_k:
    cmp %r12, %rsi                # nk
    jge .L_phase1_k_done

    # right_row = B + k * (nj*8)
    mov %rsi, %r10
    imul %rbp, %r10               # k * nj
    shl $3, %r10
    add %rcx, %r10                # right_row in R10

    # k_offset = k*8
    mov %rsi, %r8
    shl $3, %r8
    mov %r8, (%rsp)               # store k_offset

    xor %rdi, %rdi                # i = 0
.L_phase1_i:
    cmp %rbx, %rdi                # ni
    jge .L_phase1_i_done

    # left_row = A + i * stride_left
    mov %rdi, %r9
    imul %rdx, %r9                # i * stride_left
    add %rax, %r9                 # left_row in R9

    # Load left[i][k] and broadcast
    mov (%rsp), %r8               # k_offset
    vmovsd (%r9,%r8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # out_row = E + i * (nj*8)
    mov %rdi, %r11
    imul %rbp, %r11               # i * nj
    shl $3, %r11
    add %r15, %r11                # out_row in R11

    xor %r8, %r8                  # j = 0
.L_phase1_j_vec:
    mov %rbp, %rax
    sub $4, %rax
    cmp %r8, %rax
    jl .L_phase1_j_scalar

    mov %r8, %rax
    shl $3, %rax                  # j*8
    vmovupd (%r10,%rax), %ymm1    # right[k][j..j+3]
    vmovupd (%r11,%rax), %ymm2    # E[i][j..j+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r11,%rax)
    add $4, %r8
    jmp .L_phase1_j_vec

.L_phase1_j_scalar:
    cmp %rbp, %r8
    jge .L_phase1_i_next
    mov %r8, %rax
    shl $3, %rax
    vmovsd (%r10,%rax), %xmm1
    vmovsd (%r11,%rax), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r11,%rax)
    inc %r8
    jmp .L_phase1_j_scalar

.L_phase1_i_next:
    inc %rdi
    jmp .L_phase1_i

.L_phase1_i_done:
    inc %rsi
    jmp .L_phase1_k

.L_phase1_k_done:

    # ============================================================
    # Phase 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    # Zero F
    mov 112(%rsp), %r11           # F (out_base)
    xor %rdi, %rdi                # i = 0
.L_zero_F_i:
    cmp %rbp, %rdi                # nj
    jge .L_zero_F_done
    mov %rdi, %r9
    imul %r13, %r9                # i * nl
    shl $3, %r9
    add %r11, %r9                 # out_row
    xor %r8, %r8                  # j = 0
.L_zero_F_j_vec:
    mov %r13, %rax
    sub $4, %rax
    cmp %r8, %rax
    jl .L_zero_F_j_scalar
    mov %r8, %rax
    shl $3, %rax
    vmovupd %ymm4, (%r9,%rax)
    add $4, %r8
    jmp .L_zero_F_j_vec
.L_zero_F_j_scalar:
    cmp %r13, %r8
    jge .L_zero_F_i_next
    mov %r8, %rax
    shl $3, %rax
    vmovsd %xmm4, (%r9,%rax)
    inc %r8
    jmp .L_zero_F_j_scalar
.L_zero_F_i_next:
    inc %rdi
    jmp .L_zero_F_i
.L_zero_F_done:

    # Main multiplication F = C * D
    mov 120(%rsp), %rax           # C (left_base)
    mov 128(%rsp), %rcx           # D (right_base)
    mov %r14, %rdx                # stride_left = nm*8
    shl $3, %rdx

    xor %rsi, %rsi                # k = 0
.L_phase2_k:
    cmp %r14, %rsi                # nm
    jge .L_phase2_k_done

    # right_row = D + k * (nl*8)
    mov %rsi, %r10
    imul %r13, %r10               # k * nl
    shl $3, %r10
    add %rcx, %r10                # right_row in R10

    # k_offset = k*8
    mov %rsi, %r8
    shl $3, %r8
    mov %r8, (%rsp)

    xor %rdi, %rdi                # i = 0
.L_phase2_i:
    cmp %rbp, %rdi                # nj
    jge .L_phase2_i_done

    # left_row = C + i * stride_left
    mov %rdi, %r9
    imul %rdx, %r9
    add %rax, %r9                 # left_row in R9

    # Load left[i][k]
    mov (%rsp), %r8               # k_offset
    vmovsd (%r9,%r8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # out_row = F + i * (nl*8)
    mov %rdi, %r9
    imul %r13, %r9
    shl $3, %r9
    add %r11, %r9                 # out_row in R9

    xor %r8, %r8                  # j = 0
.L_phase2_j_vec:
    mov %r13, %rax
    sub $4, %rax
    cmp %r8, %rax
    jl .L_phase2_j_scalar

    mov %r8, %rax
    shl $3, %rax
    vmovupd (%r10,%rax), %ymm1
    vmovupd (%r9,%rax), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r9,%rax)
    add $4, %r8
    jmp .L_phase2_j_vec

.L_phase2_j_scalar:
    cmp %r13, %r8
    jge .L_phase2_i_next
    mov %r8, %rax
    shl $3, %rax
    vmovsd (%r10,%rax), %xmm1
    vmovsd (%r9,%rax), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r9,%rax)
    inc %r8
    jmp .L_phase2_j_scalar

.L_phase2_i_next:
    inc %rdi
    jmp .L_phase2_i

.L_phase2_i_done:
    inc %rsi
    jmp .L_phase2_k

.L_phase2_k_done:

    # ============================================================
    # Phase 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    # Zero G
    mov 136(%rsp), %r11           # G (out_base)
    xor %rdi, %rdi                # i = 0
.L_zero_G_i:
    cmp %rbx, %rdi                # ni
    jge .L_zero_G_done
    mov %rdi, %r9
    imul %r13, %r9                # i * nl
    shl $3, %r9
    add %r11, %r9                 # out_row
    xor %r8, %r8                  # j = 0
.L_zero_G_j_vec:
    mov %r13, %rax
    sub $4, %rax
    cmp %r8, %rax
    jl .L_zero_G_j_scalar
    mov %r8, %rax
    shl $3, %rax
    vmovupd %ymm4, (%r9,%rax)
    add $4, %r8
    jmp .L_zero_G_j_vec
.L_zero_G_j_scalar:
    cmp %r13, %r8
    jge .L_zero_G_i_next
    mov %r8, %rax
    shl $3, %rax
    vmovsd %xmm4, (%r9,%rax)
    inc %r8
    jmp .L_zero_G_j_scalar
.L_zero_G_i_next:
    inc %rdi
    jmp .L_zero_G_i
.L_zero_G_done:

    # Main multiplication G = E * F
    mov 112(%rsp), %rcx           # F (right_base)
    # left_base = E in %r15
    mov %rbp, %rdx                # stride_left = nj*8
    shl $3, %rdx

    xor %rsi, %rsi                # k = 0
.L_phase3_k:
    cmp %rbp, %rsi                # nj
    jge .L_phase3_k_done

    # right_row = F + k * (nl*8)
    mov %rsi, %r10
    imul %r13, %r10               # k * nl
    shl $3, %r10
    add %rcx, %r10                # right_row in R10

    # k_offset = k*8
    mov %rsi, %r8
    shl $3, %r8
    mov %r8, (%rsp)

    xor %rdi, %rdi                # i = 0
.L_phase3_i:
    cmp %rbx, %rdi                # ni
    jge .L_phase3_i_done

    # left_row = E + i * stride_left
    mov %rdi, %r9
    imul %rdx, %r9
    add %r15, %r9                 # left_row in R9

    # Load left[i][k]
    mov (%rsp), %r8               # k_offset
    vmovsd (%r9,%r8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # out_row = G + i * (nl*8)
    mov %rdi, %r9
    imul %r13, %r9
    shl $3, %r9
    add %r11, %r9                 # out_row in R9

    xor %r8, %r8                  # j = 0
.L_phase3_j_vec:
    mov %r13, %rax
    sub $4, %rax
    cmp %r8, %rax
    jl .L_phase3_j_scalar

    mov %r8, %rax
    shl $3, %rax
    vmovupd (%r10,%rax), %ymm1
    vmovupd (%r9,%rax), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r9,%rax)
    add $4, %r8
    jmp .L_phase3_j_vec

.L_phase3_j_scalar:
    cmp %r13, %r8
    jge .L_phase3_i_next
    mov %r8, %rax
    shl $3, %rax
    vmovsd (%r10,%rax), %xmm1
    vmovsd (%r9,%rax), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r9,%rax)
    inc %r8
    jmp .L_phase3_j_scalar

.L_phase3_i_next:
    inc %rdi
    jmp .L_phase3_i

.L_phase3_i_done:
    inc %rsi
    jmp .L_phase3_k

.L_phase3_k_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    add $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
