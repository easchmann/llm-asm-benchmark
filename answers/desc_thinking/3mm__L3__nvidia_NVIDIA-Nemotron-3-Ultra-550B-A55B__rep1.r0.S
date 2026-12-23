.section .text
.globl mm3
.type mm3, @function
.align 16
mm3:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96                 # space for saved arguments

    # Save register arguments
    mov [rsp], rdi              # ni
    mov [rsp+8], rsi            # nj
    mov [rsp+16], rdx           # nk
    mov [rsp+24], rcx           # nl
    mov [rsp+32], r8            # nm
    mov [rsp+40], r9            # E

    # Save stack arguments
    mov rax, [rbp+16]           # A
    mov [rsp+48], rax
    mov rax, [rbp+24]           # B
    mov [rsp+56], rax
    mov rax, [rbp+32]           # F
    mov [rsp+64], rax
    mov rax, [rbp+40]           # C
    mov [rsp+72], rax
    mov rax, [rbp+48]           # D
    mov [rsp+80], rax
    mov rax, [rbp+56]           # G
    mov [rsp+88], rax

    ################################################################
    # Multiplication 1: E = A * B   (ni x nk * nk x nj -> ni x nj)
    ################################################################
    mov rbp, [rsp]              # ni -> M (i counter)
    mov r11, [rsp+16]           # nk -> K
    mov r12, [rsp+8]            # nj -> N
    mov r9,  [rsp+40]           # E  -> output
    mov rax, [rsp+48]           # A
    mov rbx, [rsp+56]           # B

    # N8 = N*8, K8 = K*8, vec_count = N/4
    mov r14, r12
    shl r14, 3                  # r14 = nj*8
    mov r15, r11
    shl r15, 3                  # r15 = nk*8
    mov r10, r14
    shr r10, 5                  # r10 = nj/4

    # Zero E (size ni * nj)
    mov rdx, rbp
    imul rdx, r12               # rdx = ni * nj
    mov rdi, r9
    mov rcx, rdx
    shr rcx, 2
    vxorpd ymm0, ymm0, ymm0
    test rcx, rcx
    jz .L_zero1_scalar
.L_zero1_vec:
    vmovupd [rdi], ymm0
    add rdi, 32
    dec rcx
    jnz .L_zero1_vec
.L_zero1_scalar:
    and rdx, 3
    jz .L_after_zero1
.L_zero1_scalar_loop:
    vmovsd [rdi], xmm0
    add rdi, 8
    dec rdx
    jnz .L_zero1_scalar_loop
.L_after_zero1:

    # Main multiplication loops
    test rbp, rbp
    jz .L_after_mul1
    mov rcx, rax                # A_row_ptr
    mov r8, r9                  # C_row_ptr (E)
.L_mul1_i_loop:
    xor rsi, rsi                # k = 0
    mov r13, rbx                # B_row_ptr
    test r11, r11               # K
    jz .L_mul1_i_loop_next
.L_mul1_k_loop:
    vmovsd xmm1, [rcx + rsi*8]
    vbroadcastsd ymm1, xmm1

    mov rdx, r10                # vec_count
    xor rdi, rdi                # byte offset
    test rdx, rdx
    jz .L_mul1_scalar_loop
.L_mul1_vec_loop:
    vmovupd ymm2, [r13 + rdi]
    vmovupd ymm3, [r8 + rdi]
    vmulpd ymm4, ymm1, ymm2
    vaddpd ymm3, ymm3, ymm4
    vmovupd [r8 + rdi], ymm3
    add rdi, 32
    dec rdx
    jnz .L_mul1_vec_loop
.L_mul1_scalar_loop:
    cmp rdi, r14
    jae .L_mul1_k_loop_next
    vmovsd xmm2, [r13 + rdi]
    vmovsd xmm3, [r8 + rdi]
    vmulsd xmm4, xmm1, xmm2
    vaddsd xmm3, xmm3, xmm4
    vmovsd [r8 + rdi], xmm3
    add rdi, 8
    cmp rdi, r14
    jb .L_mul1_scalar_loop
.L_mul1_k_loop_next:
    inc rsi
    cmp rsi, r11
    jge .L_mul1_i_loop_next
    add r13, r14                # B_row_ptr += nj*8
    jmp .L_mul1_k_loop
.L_mul1_i_loop_next:
    add rcx, r15                # A_row_ptr += nk*8
    add r8, r14                 # C_row_ptr += nj*8
    dec rbp
    jnz .L_mul1_i_loop
.L_after_mul1:

    ################################################################
    # Multiplication 2: F = C * D   (nj x nm * nm x nl -> nj x nl)
    ################################################################
    mov rbp, [rsp+8]            # nj -> M
    mov r11, [rsp+32]           # nm -> K
    mov r12, [rsp+24]           # nl -> N
    mov r9,  [rsp+64]           # F  -> output
    mov rax, [rsp+72]           # C
    mov rbx, [rsp+80]           # D

    mov r14, r12
    shl r14, 3                  # r14 = nl*8
    mov r15, r11
    shl r15, 3                  # r15 = nm*8
    mov r10, r14
    shr r10, 5                  # r10 = nl/4

    # Zero F (size nj * nl)
    mov rdx, rbp
    imul rdx, r12
    mov rdi, r9
    mov rcx, rdx
    shr rcx, 2
    vxorpd ymm0, ymm0, ymm0
    test rcx, rcx
    jz .L_zero2_scalar
.L_zero2_vec:
    vmovupd [rdi], ymm0
    add rdi, 32
    dec rcx
    jnz .L_zero2_vec
.L_zero2_scalar:
    and rdx, 3
    jz .L_after_zero2
.L_zero2_scalar_loop:
    vmovsd [rdi], xmm0
    add rdi, 8
    dec rdx
    jnz .L_zero2_scalar_loop
.L_after_zero2:

    test rbp, rbp
    jz .L_after_mul2
    mov rcx, rax
    mov r8, r9
.L_mul2_i_loop:
    xor rsi, rsi
    mov r13, rbx
    test r11, r11
    jz .L_mul2_i_loop_next
.L_mul2_k_loop:
    vmovsd xmm1, [rcx + rsi*8]
    vbroadcastsd ymm1, xmm1

    mov rdx, r10
    xor rdi, rdi
    test rdx, rdx
    jz .L_mul2_scalar_loop
.L_mul2_vec_loop:
    vmovupd ymm2, [r13 + rdi]
    vmovupd ymm3, [r8 + rdi]
    vmulpd ymm4, ymm1, ymm2
    vaddpd ymm3, ymm3, ymm4
    vmovupd [r8 + rdi], ymm3
    add rdi, 32
    dec rdx
    jnz .L_mul2_vec_loop
.L_mul2_scalar_loop:
    cmp rdi, r14
    jae .L_mul2_k_loop_next
    vmovsd xmm2, [r13 + rdi]
    vmovsd xmm3, [r8 + rdi]
    vmulsd xmm4, xmm1, xmm2
    vaddsd xmm3, xmm3, xmm4
    vmovsd [r8 + rdi], xmm3
    add rdi, 8
    cmp rdi, r14
    jb .L_mul2_scalar_loop
.L_mul2_k_loop_next:
    inc rsi
    cmp rsi, r11
    jge .L_mul2_i_loop_next
    add r13, r14
    jmp .L_mul2_k_loop
.L_mul2_i_loop_next:
    add rcx, r15
    add r8, r14
    dec rbp
    jnz .L_mul2_i_loop
.L_after_mul2:

    ################################################################
    # Multiplication 3: G = E * F   (ni x nj * nj x nl -> ni x nl)
    ################################################################
    mov rbp, [rsp]              # ni -> M
    mov r11, [rsp+8]            # nj -> K
    mov r12, [rsp+24]           # nl -> N
    mov r9,  [rsp+88]           # G  -> output
    mov rax, [rsp+40]           # E
    mov rbx, [rsp+64]           # F

    mov r14, r12
    shl r14, 3                  # r14 = nl*8
    mov r15, r11
    shl r15, 3                  # r15 = nj*8
    mov r10, r14
    shr r10, 5                  # r10 = nl/4

    # Zero G (size ni * nl)
    mov rdx, rbp
    imul rdx, r12
    mov rdi, r9
    mov rcx, rdx
    shr rcx, 2
    vxorpd ymm0, ymm0, ymm0
    test rcx, rcx
    jz .L_zero3_scalar
.L_zero3_vec:
    vmovupd [rdi], ymm0
    add rdi, 32
    dec rcx
    jnz .L_zero3_vec
.L_zero3_scalar:
    and rdx, 3
    jz .L_after_zero3
.L_zero3_scalar_loop:
    vmovsd [rdi], xmm0
    add rdi, 8
    dec rdx
    jnz .L_zero3_scalar_loop
.L_after_zero3:

    test rbp, rbp
    jz .L_after_mul3
    mov rcx, rax
    mov r8, r9
.L_mul3_i_loop:
    xor rsi, rsi
    mov r13, rbx
    test r11, r11
    jz .L_mul3_i_loop_next
.L_mul3_k_loop:
    vmovsd xmm1, [rcx + rsi*8]
    vbroadcastsd ymm1, xmm1

    mov rdx, r10
    xor rdi, rdi
    test rdx, rdx
    jz .L_mul3_scalar_loop
.L_mul3_vec_loop:
    vmovupd ymm2, [r13 + rdi]
    vmovupd ymm3, [r8 + rdi]
    vmulpd ymm4, ymm1, ymm2
    vaddpd ymm3, ymm3, ymm4
    vmovupd [r8 + rdi], ymm3
    add rdi, 32
    dec rdx
    jnz .L_mul3_vec_loop
.L_mul3_scalar_loop:
    cmp rdi, r14
    jae .L_mul3_k_loop_next
    vmovsd xmm2, [r13 + rdi]
    vmovsd xmm3, [r8 + rdi]
    vmulsd xmm4, xmm1, xmm2
    vaddsd xmm3, xmm3, xmm4
    vmovsd [r8 + rdi], xmm3
    add rdi, 8
    cmp rdi, r14
    jb .L_mul3_scalar_loop
.L_mul3_k_loop_next:
    inc rsi
    cmp rsi, r11
    jge .L_mul3_i_loop_next
    add r13, r14
    jmp .L_mul3_k_loop
.L_mul3_i_loop_next:
    add rcx, r15
    add r8, r14
    dec rbp
    jnz .L_mul3_i_loop
.L_after_mul3:

    # Cleanup
    vzeroupper
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size mm3, .-mm3
