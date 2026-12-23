.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    # Allocate local stack for matrix pointers (6 pointers = 48 bytes, allocate 56 for alignment)
    sub rsp, 56

    # Save register arguments to callee-saved registers
    mov r12, rdi    # ni
    mov r13, rsi    # nj
    mov r14, rdx    # nk
    mov r15, rcx    # nl
    mov rbx, r8     # nm
    mov rbp, r9     # E

    # Load stack arguments (offsets from current rsp after pushes and sub)
    mov r10, [rsp+112]   # A
    mov r11, [rsp+120]   # B
    mov r8,  [rsp+128]   # F
    mov r9,  [rsp+136]   # C
    mov rdi, [rsp+144]   # D
    mov rsi, [rsp+152]   # G

    # Store matrix pointers to local stack
    mov [rsp+0], r10     # A
    mov [rsp+8], r11     # B
    mov [rsp+16], r8     # F
    mov [rsp+24], r9     # C
    mov [rsp+32], rdi    # D
    mov [rsp+40], rsi    # G
    # E is in rbp

    # ==========================================
    # Zero E (ni x nj)
    # ==========================================
    mov rax, r12        # ni
    test rax, rax
    jz zero_E_done
    mov rcx, r13        # nj
    mov r8, rcx
    shl r8, 3           # stride_E = nj*8
    mov r9, rbp         # row pointer
    xor r10, r10        # i = 0
zero_E_i:
    mov r11, r9         # element pointer
    xor rdx, rdx        # j = 0
zero_E_j:
    mov qword [r11], 0
    add r11, 8
    inc rdx
    cmp rdx, rcx
    jne zero_E_j
    add r9, r8          # next row
    inc r10
    cmp r10, rax
    jne zero_E_i
zero_E_done:

    # ==========================================
    # E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ==========================================
    mov r10, [rsp+0]    # A_base
    mov r11, [rsp+8]    # B_base
    # E_base in rbp
    mov r8, r14         # nk
    shl r8, 3           # stride_A = nk*8
    mov r9, r13         # nj
    shl r9, 3           # stride_B = stride_E = nj*8

    mov rdx, r10        # row_A = A_base
    mov rcx, rbp        # row_E = E_base
    xor rsi, rsi        # i = 0
i_loop_AB:
    xor rdi, rdi        # j = 0
j_loop_AB:
    xorpd xmm0, xmm0    # sum = 0
    mov r10, r11        # B_row_k = B_base
    xor rax, rax        # k = 0
k_loop_AB:
    movsd xmm1, [rdx + rax*8]       # A[i][k]
    movsd xmm2, [r10 + rdi*8]       # B[k][j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add r10, r9         # B_row_k += stride_B
    inc rax
    cmp rax, r14        # nk
    jne k_loop_AB
    movsd [rcx + rdi*8], xmm0       # E[i][j] = sum
    inc rdi
    cmp rdi, r13        # nj
    jne j_loop_AB
    add rdx, r8         # row_A += stride_A
    add rcx, r9         # row_E += stride_E
    inc rsi
    cmp rsi, r12        # ni
    jne i_loop_AB

    # ==========================================
    # Zero F (nj x nl)
    # ==========================================
    mov r10, [rsp+16]   # F
    mov rax, r13        # nj
    test rax, rax
    jz zero_F_done
    mov rcx, r15        # nl
    mov r8, rcx
    shl r8, 3           # stride_F = nl*8
    mov r9, r10         # row pointer
    xor rsi, rsi        # i = 0
zero_F_i:
    mov r11, r9         # element pointer
    xor rdi, rdi        # j = 0
zero_F_j:
    mov qword [r11], 0
    add r11, 8
    inc rdi
    cmp rdi, rcx
    jne zero_F_j
    add r9, r8          # next row
    inc rsi
    cmp rsi, rax
    jne zero_F_i
zero_F_done:

    # ==========================================
    # F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ==========================================
    mov r10, [rsp+24]   # C_base
    mov r11, [rsp+32]   # D_base
    mov r8,  [rsp+16]   # F_base
    mov r9, rbx         # nm
    shl r9, 3           # stride_C = nm*8
    mov rdx, r15        # nl
    shl rdx, 3          # stride_D = stride_F = nl*8

    xor rsi, rsi        # i = 0
i_loop_CD:
    xor rdi, rdi        # j = 0
j_loop_CD:
    xorpd xmm0, xmm0    # sum = 0
    mov rcx, r11        # D_row_k = D_base
    xor rax, rax        # k = 0
k_loop_CD:
    movsd xmm1, [r10 + rax*8]       # C[i][k]
    movsd xmm2, [rcx + rdi*8]       # D[k][j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add rcx, rdx        # D_row_k += stride_D
    inc rax
    cmp rax, rbx        # nm
    jne k_loop_CD
    movsd [r8 + rdi*8], xmm0       # F[i][j] = sum
    inc rdi
    cmp rdi, r15        # nl
    jne j_loop_CD
    add r10, r9         # row_C += stride_C
    add r8, rdx         # row_F += stride_F
    inc rsi
    cmp rsi, r13        # nj
    jne i_loop_CD

    # ==========================================
    # Zero G (ni x nl)
    # ==========================================
    mov r10, [rsp+40]   # G
    mov rax, r12        # ni
    test rax, rax
    jz zero_G_done
    mov rcx, r15        # nl
    mov r8, rcx
    shl r8, 3           # stride_G = nl*8
    mov r9, r10         # row pointer
    xor rsi, rsi        # i = 0
zero_G_i:
    mov r11, r9         # element pointer
    xor rdi, rdi        # j = 0
zero_G_j:
    mov qword [r11], 0
    add r11, 8
    inc rdi
    cmp rdi, rcx
    jne zero_G_j
    add r9, r8          # next row
    inc rsi
    cmp rsi, rax
    jne zero_G_i
zero_G_done:

    # ==========================================
    # G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ==========================================
    mov r10, rbp        # E_base
    mov r11, [rsp+16]   # F_base
    mov r8,  [rsp+40]   # G_base
    mov r9, r13         # nj
    shl r9, 3           # stride_E = nj*8
    mov rdx, r15        # nl
    shl rdx, 3          # stride_F = stride_G = nl*8

    xor rsi, rsi        # i = 0
i_loop_EF:
    xor rdi, rdi        # j = 0
j_loop_EF:
    xorpd xmm0, xmm0    # sum = 0
    mov rcx, r11        # F_row_k = F_base
    xor rax, rax        # k = 0
k_loop_EF:
    movsd xmm1, [r10 + rax*8]       # E[i][k]
    movsd xmm2, [rcx + rdi*8]       # F[k][j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add rcx, rdx        # F_row_k += stride_F
    inc rax
    cmp rax, r13        # nj
    jne k_loop_EF
    movsd [r8 + rdi*8], xmm0       # G[i][j] = sum
    inc rdi
    cmp rdi, r15        # nl
    jne j_loop_EF
    add r10, r9         # row_E += stride_E
    add r8, rdx         # row_G += stride_G
    inc rsi
    cmp rsi, r12        # ni
    jne i_loop_EF

    # Epilogue
    vzeroupper
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
