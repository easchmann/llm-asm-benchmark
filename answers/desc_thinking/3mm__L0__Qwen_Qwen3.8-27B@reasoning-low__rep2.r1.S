    .globl mm3
    .type mm3, @function
    .size mm3, .-mm3

mm3:
    push rbp
    mov rbp, rsp
    sub rsp, 144

    # Save parameters to stack
    mov [rbp-8], rdi            # ni
    mov [rbp-16], rsi           # nj
    mov [rbp-24], rdx           # nk
    mov [rbp-32], rcx           # nl
    mov [rbp-40], r8            # nm
    mov [rbp-48], r9            # E
    mov [rbp-56], [rbp+16]     # A
    mov [rbp-64], [rbp+24]     # B
    mov [rbp-72], [rbp+32]     # F
    mov [rbp-80], [rbp+40]     # C
    mov [rbp-88], [rbp+48]     # D
    mov [rbp-96], [rbp+56]     # G

    # Save callee-saved registers
    mov [rbp-104], rbx
    mov [rbp-112], r12
    mov [rbp-120], r13
    mov [rbp-128], r14
    mov [rbp-136], r15

    ############################################################
    # Phase 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    ############################################################
    xor rbx, rbx
.p1_i:
    mov rax, [rbp-8]            # ni
    cmp rbx, rax
    jge .p1_done

    # r14 = &A[i][0]
    mov r14, [rbp-56]
    mov rax, [rbp-24]           # nk
    imul rax, rbx
    lea r14, [r14 + rax*8]

    # r12 = &E[i][0]
    mov r12, [rbp-48]
    mov rax, [rbp-16]           # nj
    imul rax, rbx
    lea r12, [r12 + rax*8]

    # r15 = B base
    mov r15, [rbp-64]

    # Vectorized: 4 columns at a time
    xor rsi, rsi
.p1_jv:
    mov rax, [rbp-16]           # nj
    shr rax, 2
    cmp rsi, rax
    jge .p1_jr

    vpxor ymm0, ymm0, ymm0
    xor r8, r8
.p1_kv:
    mov rax, [rbp-24]           # nk
    cmp r8, rax
    jge .p1_kdv
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-16]            # nj
    imul r9, r8
    lea r9, [r9*8 + rsi*32]
    vmovupd ymm2, [r15 + r9]
    vbroadcastsd ymm1, xmm1
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    inc r8
    jmp .p1_kv
.p1_kdv:
    vmovupd [r12 + rsi*32], ymm0
    inc rsi
    jmp .p1_jv

    # Scalar remainder
.p1_jr:
    mov rax, [rbp-16]           # nj
    shr rax, 2
    sal rax, 2
    cmp rsi, rax
    jge .p1_ni

    vxorpd xmm0, xmm0, xmm0
    xor r8, r8
.p1_kr:
    mov rax, [rbp-24]           # nk
    cmp r8, rax
    jge .p1_kdr
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-16]            # nj
    imul r9, r8
    lea r9, [r9*8 + rsi*8]
    vmovsd xmm2, [r15 + r9]
    vmulpd xmm1, xmm1, xmm2
    vaddpd xmm0, xmm0, xmm1
    inc r8
    jmp .p1_kr
.p1_kdr:
    vmovsd [r12 + rsi*8], xmm0
    inc rsi
    jmp .p1_jr

.p1_ni:
    inc rbx
    jmp .p1_i
.p1_done:

    ############################################################
    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    ############################################################
    xor rbx, rbx
.p2_i:
    mov rax, [rbp-16]           # nj
    cmp rbx, rax
    jge .p2_done

    # r14 = &C[i][0]
    mov r14, [rbp-80]
    mov rax, [rbp-40]           # nm
    imul rax, rbx
    lea r14, [r14 + rax*8]

    # r12 = &F[i][0]
    mov r12, [rbp-72]
    mov rax, [rbp-32]           # nl
    imul rax, rbx
    lea r12, [r12 + rax*8]

    # r15 = D base
    mov r15, [rbp-88]

    # Vectorized: 4 columns at a time
    xor rsi, rsi
.p2_jv:
    mov rax, [rbp-32]           # nl
    shr rax, 2
    cmp rsi, rax
    jge .p2_jr

    vpxor ymm0, ymm0, ymm0
    xor r8, r8
.p2_kv:
    mov rax, [rbp-40]           # nm
    cmp r8, rax
    jge .p2_kdv
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-32]            # nl
    imul r9, r8
    lea r9, [r9*8 + rsi*32]
    vmovupd ymm2, [r15 + r9]
    vbroadcastsd ymm1, xmm1
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    inc r8
    jmp .p2_kv
.p2_kdv:
    vmovupd [r12 + rsi*32], ymm0
    inc rsi
    jmp .p2_jv

    # Scalar remainder
.p2_jr:
    mov rax, [rbp-32]           # nl
    shr rax, 2
    sal rax, 2
    cmp rsi, rax
    jge .p2_ni

    vxorpd xmm0, xmm0, xmm0
    xor r8, r8
.p2_kr:
    mov rax, [rbp-40]           # nm
    cmp r8, rax
    jge .p2_kdr
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-32]            # nl
    imul r9, r8
    lea r9, [r9*8 + rsi*8]
    vmovsd xmm2, [r15 + r9]
    vmulpd xmm1, xmm1, xmm2
    vaddpd xmm0, xmm0, xmm1
    inc r8
    jmp .p2_kr
.p2_kdr:
    vmovsd [r12 + rsi*8], xmm0
    inc rsi
    jmp .p2_jr

.p2_ni:
    inc rbx
    jmp .p2_i
.p2_done:

    ############################################################
    # Phase 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    ############################################################
    xor rbx, rbx
.p3_i:
    mov rax, [rbp-8]            # ni
    cmp rbx, rax
    jge .p3_done

    # r14 = &E[i][0]
    mov r14, [rbp-48]
    mov rax, [rbp-16]           # nj
    imul rax, rbx
    lea r14, [r14 + rax*8]

    # r12 = &G[i][0]
    mov r12, [rbp-96]
    mov rax, [rbp-32]           # nl
    imul rax, rbx
    lea r12, [r12 + rax*8]

    # r15 = F base
    mov r15, [rbp-72]

    # Vectorized: 4 columns at a time
    xor rsi, rsi
.p3_jv:
    mov rax, [rbp-32]           # nl
    shr rax, 2
    cmp rsi, rax
    jge .p3_jr

    vpxor ymm0, ymm0, ymm0
    xor r8, r8
.p3_kv:
    mov rax, [rbp-16]           # nj
    cmp r8, rax
    jge .p3_kdv
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-32]            # nl
    imul r9, r8
    lea r9, [r9*8 + rsi*32]
    vmovupd ymm2, [r15 + r9]
    vbroadcastsd ymm1, xmm1
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    inc r8
    jmp .p3_kv
.p3_kdv:
    vmovupd [r12 + rsi*32], ymm0
    inc rsi
    jmp .p3_jv

    # Scalar remainder
.p3_jr:
    mov rax, [rbp-32]           # nl
    shr rax, 2
    sal rax, 2
    cmp rsi, rax
    jge .p3_ni

    vxorpd xmm0, xmm0, xmm0
    xor r8, r8
.p3_kr:
    mov rax, [rbp-16]           # nj
    cmp r8, rax
    jge .p3_kdr
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-32]            # nl
    imul r9, r8
    lea r9, [r9*8 + rsi*8]
    vmovsd xmm2, [r15 + r9]
    vmulpd xmm1, xmm1, xmm2
    vaddpd xmm0, xmm0, xmm1
    inc r8
    jmp .p3_kr
.p3_kdr:
    vmovsd [r12 + rsi*8], xmm0
    inc rsi
    jmp .p3_jr

.p3_ni:
    inc rbx
    jmp .p3_i
.p3_done:

    # Restore callee-saved registers and return
    vzeroupper
    mov rbx, [rbp-104]
    mov r12, [rbp-112]
    mov r13, [rbp-120]
    mov r14, [rbp-128]
    mov r15, [rbp-136]
    leave
    ret
