.intel_syntax noprefix

    .section .text
    .globl mm3
    .type mm3, @function

mm3:
    push rbp
    push r15
    push r14
    push r13
    push r12
    push rbx
    push rax
    mov rbp, rsp
    sub rsp, 144

    # Stack layout after prologue:
    # [rbp+56]  = return address
    # [rbp+64]  = A
    # [rbp+72]  = B
    # [rbp+80]  = F
    # [rbp+88]  = C
    # [rbp+96]  = D
    # [rbp+104] = G

    # Save arguments to local variables
    mov [rbp-8],   rdi         # ni
    mov [rbp-16],  rsi         # nj
    mov [rbp-24],  rdx         # nk
    mov [rbp-32],  rcx         # nl
    mov [rbp-40],  r8          # nm
    mov [rbp-48],  r9          # E
    mov [rbp-56],  [rbp+64]    # A
    mov [rbp-64],  [rbp+72]    # B
    mov [rbp-72],  [rbp+80]    # F
    mov [rbp-80],  [rbp+88]    # C
    mov [rbp-88],  [rbp+96]    # D
    mov [rbp-96],  [rbp+104]   # G

    # Precompute row strides in bytes
    mov rax, [rbp-24]         # nk
    shl rax, 3
    mov [rbp-104], rax        # s_nk = nk * 8

    mov rax, [rbp-16]         # nj
    shl rax, 3
    mov [rbp-112], rax        # s_nj = nj * 8

    mov rax, [rbp-40]         # nm
    shl rax, 3
    mov [rbp-120], rax        # s_nm = nm * 8

    mov rax, [rbp-32]         # nl
    shl rax, 3
    mov [rbp-128], rax        # s_nl = nl * 8

    # ==================================================
    # Multiply 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ==================================================
    mov r10, [rbp-8]          # ni
    dec r10
    jl .Lm1_done

.Lm1_i:
    # i = r10
    # A row base = A + i * s_nk
    mov r13, [rbp-56]         # A
    mov rax, [rbp-104]        # s_nk
    imul rax, r10, rax
    add r13, rax

    # E row base = E + i * s_nj
    mov r15, [rbp-48]         # E
    mov rax, [rbp-112]        # s_nj
    imul rax, r10, rax
    add r15, rax

    mov rbx, [rbp-112]        # B column stride = s_nj

    mov r11, [rbp-16]         # nj
    dec r11
    jl .Lm1_i_done

.Lm1_j:
    # j = r11
    mov rax, r13              # A_ptr = A row base
    mov r14, [rbp-64]         # B
    lea r14, [r14 + r11*8]    # B_ptr = B + j*8

    xorpd xmm0, xmm0
    mov r12, [rbp-24]         # nk
    dec r12
    jl .Lm1_store

.Lm1_k:
    movsd xmm1, [rax]         # A[i][k]
    movsd xmm2, [r14]         # B[k][j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add rax, 8
    add r14, rbx
    dec r12
    jge .Lm1_k

.Lm1_store:
    movsd [r15], xmm0
    add r15, 8

.Lm1_i_done:
    dec r10
    jge .Lm1_i

.Lm1_done:

    # ==================================================
    # Multiply 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # ==================================================
    mov r10, [rbp-16]         # nj
    dec r10
    jl .Lm2_done

.Lm2_i:
    # i = r10
    # C row base = C + i * s_nm
    mov r13, [rbp-80]         # C
    mov rax, [rbp-120]        # s_nm
    imul rax, r10, rax
    add r13, rax

    # F row base = F + i * s_nl
    mov r15, [rbp-72]         # F
    mov rax, [rbp-128]        # s_nl
    imul rax, r10, rax
    add r15, rax

    mov rbx, [rbp-128]        # D column stride = s_nl

    mov r11, [rbp-32]         # nl
    dec r11
    jl .Lm2_i_done

.Lm2_j:
    # j = r11
    mov rax, r13              # C_ptr = C row base
    mov r14, [rbp-88]         # D
    lea r14, [r14 + r11*8]    # D_ptr = D + j*8

    xorpd xmm0, xmm0
    mov r12, [rbp-40]         # nm
    dec r12
    jl .Lm2_store

.Lm2_k:
    movsd xmm1, [rax]         # C[i][k]
    movsd xmm2, [r14]         # D[k][j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add rax, 8
    add r14, rbx
    dec r12
    jge .Lm2_k

.Lm2_store:
    movsd [r15], xmm0
    add r15, 8

.Lm2_i_done:
    dec r10
    jge .Lm2_i

.Lm2_done:

    # ==================================================
    # Multiply 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # ==================================================
    mov r10, [rbp-8]          # ni
    dec r10
    jl .Lm3_done

.Lm3_i:
    # i = r10
    # E row base = E + i * s_nj
    mov r13, [rbp-48]         # E
    mov rax, [rbp-112]        # s_nj
    imul rax, r10, rax
    add r13, rax

    # G row base = G + i * s_nl
    mov r15, [rbp-96]         # G
    mov rax, [rbp-128]        # s_nl
    imul rax, r10, rax
    add r15, rax

    mov rbx, [rbp-128]        # F column stride = s_nl

    mov r11, [rbp-32]         # nl
    dec r11
    jl .Lm3_i_done

.Lm3_j:
    # j = r11
    mov rax, r13              # E_ptr = E row base
    mov r14, [rbp-72]         # F
    lea r14, [r14 + r11*8]    # F_ptr = F + j*8

    xorpd xmm0, xmm0
    mov r12, [rbp-16]         # nj
    dec r12
    jl .Lm3_store

.Lm3_k:
    movsd xmm1, [rax]         # E[i][k]
    movsd xmm2, [r14]         # F[k][j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add rax, 8
    add r14, rbx
    dec r12
    jge .Lm3_k

.Lm3_store:
    movsd [r15], xmm0
    add r15, 8

.Lm3_i_done:
    dec r10
    jge .Lm3_i

.Lm3_done:

    # Epilogue
    add rsp, 144
    pop rax
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret

    .size mm3, .-mm3
