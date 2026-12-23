.globl mm3
.text

mm3:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104

    # Save arguments
    mov [rbp-8],  rdi           # ni
    mov [rbp-16], rsi           # nj
    mov [rbp-24], rdx           # nk
    mov [rbp-32], rcx           # nl
    mov [rbp-40], r8            # nm
    mov [rbp-48], r9            # E
    mov [rbp-56], [rbp+16]      # A
    mov [rbp-64], [rbp+24]      # B
    mov [rbp-72], [rbp+32]      # F
    mov [rbp-80], [rbp+40]      # C
    mov [rbp-88], [rbp+48]      # D
    mov [rbp-96], [rbp+56]      # G

    # ============================
    # E = A * B  (ni×nj) = (ni×nk)·(nk×nj)
    # E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    # ============================
    mov rax, 0
.e_i:
    cmp rax, [rbp-8]
    jge .e_done

    # r12 = &A[i*nk]
    mov r12, [rbp-24]
    imul r12, rax
    shl r12, 3
    add r12, [rbp-56]

    # r14 = &E[i*nj]
    mov r14, [rbp-16]
    imul r14, rax
    shl r14, 3
    add r14, [rbp-48]

    mov rbx, 0
.e_j:
    cmp rbx, [rbp-16]
    jge .e_j_done

    # r10 = &B[k*nj + j] at k=0 → B + j*8
    mov r10, [rbp-64]
    lea r10, [r10 + rbx*8]

    # r11 = nj * 8 (stride through B for successive k)
    mov r11, [rbp-16]
    shl r11, 3

    xorpd xmm0, xmm0
    mov rcx, 0
.e_k:
    cmp rcx, [rbp-24]
    jge .e_k_done
    movsd xmm1, [r12]
    movsd xmm2, [r10]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add r12, 8
    add r10, r11
    inc rcx
    jmp .e_k
.e_k_done:
    movsd [r14 + rbx*8], xmm0

    inc rbx
    jmp .e_j
.e_j_done:
    inc rax
    jmp .e_i
.e_done:

    # ============================
    # F = C * D  (nj×nl) = (nj×nm)·(nm×nl)
    # F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    # ============================
    mov rax, 0
.f_i:
    cmp rax, [rbp-16]
    jge .f_done

    # r12 = &C[i*nm]
    mov r12, [rbp-40]
    imul r12, rax
    shl r12, 3
    add r12, [rbp-80]

    # r14 = &F[i*nl]
    mov r14, [rbp-32]
    imul r14, rax
    shl r14, 3
    add r14, [rbp-72]

    mov rbx, 0
.f_j:
    cmp rbx, [rbp-32]
    jge .f_j_done

    # r10 = &D[k*nl + j] at k=0 → D + j*8
    mov r10, [rbp-88]
    lea r10, [r10 + rbx*8]

    # r11 = nl * 8
    mov r11, [rbp-32]
    shl r11, 3

    xorpd xmm0, xmm0
    mov rcx, 0
.f_k:
    cmp rcx, [rbp-40]
    jge .f_k_done
    movsd xmm1, [r12]
    movsd xmm2, [r10]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add r12, 8
    add r10, r11
    inc rcx
    jmp .f_k
.f_k_done:
    movsd [r14 + rbx*8], xmm0

    inc rbx
    jmp .f_j
.f_j_done:
    inc rax
    jmp .f_i
.f_done:

    # ============================
    # G = E * F  (ni×nl) = (ni×nj)·(nj×nl)
    # G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    # ============================
    mov rax, 0
.g_i:
    cmp rax, [rbp-8]
    jge .g_done

    # r12 = &E[i*nj]
    mov r12, [rbp-16]
    imul r12, rax
    shl r12, 3
    add r12, [rbp-48]

    # r14 = &G[i*nl]
    mov r14, [rbp-32]
    imul r14, rax
    shl r14, 3
    add r14, [rbp-96]

    mov rbx, 0
.g_j:
    cmp rbx, [rbp-32]
    jge .g_j_done

    # r10 = &F[k*nl + j] at k=0 → F + j*8
    mov r10, [rbp-72]
    lea r10, [r10 + rbx*8]

    # r11 = nl * 8
    mov r11, [rbp-32]
    shl r11, 3

    xorpd xmm0, xmm0
    mov rcx, 0
.g_k:
    cmp rcx, [rbp-16]
    jge .g_k_done
    movsd xmm1, [r12]
    movsd xmm2, [r10]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    add r12, 8
    add r10, r11
    inc rcx
    jmp .g_k
.g_k_done:
    movsd [r14 + rbx*8], xmm0

    inc rbx
    jmp .g_j
.g_j_done:
    inc rax
    jmp .g_i
.g_done:

    # Epilogue
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
