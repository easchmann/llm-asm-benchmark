.code64
.text
.globl mm3
.type mm3, @function

mm3:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp
    sub rsp, 96

    # Save arguments
    # Regs: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack: A=[rbp+56], B=[rbp+64], F=[rbp+72], C=[rbp+80], D=[rbp+88], G=[rbp+96]
    mov [rbp-8],  rdi          # ni
    mov [rbp-16], rsi          # nj
    mov [rbp-24], rdx          # nk
    mov [rbp-32], rcx          # nl
    mov [rbp-40], r8           # nm
    mov [rbp-48], r9           # E
    mov [rbp-56], [rbp+56]     # A
    mov [rbp-64], [rbp+64]     # B
    mov [rbp-72], [rbp+72]     # F
    mov [rbp-80], [rbp+80]     # C
    mov [rbp-88], [rbp+88]     # D
    mov [rbp-96], [rbp+96]     # G

    # ============================================================
    # Step 1: E = A * B   (ni x nj = (ni x nk) * (nk x nj))
    # ============================================================
    mov r12, 0                # i
    mov rcx, [rbp-8]          # ni bound
    test rcx, rcx
    jle .mm1_done
.mm1_i:
    # rbx = A + i*nk*8  (base of row i in A)
    mov rax, [rbp-24]         # nk
    imul rax, r12
    shl rax, 3
    add rax, [rbp-56]         # + A
    mov rbx, rax

    mov r13, 0                # j
    mov rax, [rbp-16]         # nj
    test rax, rax
    jle .mm1_next_i
.mm1_j:
    # r15 = B + j*8 (start of column j in B)
    lea r15, [r13*8]
    add r15, [rbp-64]         # + B
    # rcx = nj*8 (stride through B rows)
    mov rcx, [rbp-16]
    shl rcx, 3

    # rax = pointer into row i of A (advances by 8)
    mov rax, rbx
    mov r14, [rbp-24]         # nk (k counter)
    xorpd xmm0, xmm0
    test r14, r14
    jle .mm1_store
.mm1_k:
    movsd xmm1, [rax]
    add rax, 8
    movsd xmm2, [r15]
    add r15, rcx
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    dec r14
    jne .mm1_k
.mm1_store:
    # E[i*nj + j] = xmm0
    mov rax, [rbp-16]         # nj
    imul rax, r12
    add rax, r13
    shl rax, 3
    add rax, [rbp-48]         # + E
    movsd [rax], xmm0

    inc r13
    mov rcx, [rbp-16]         # nj
    cmp r13, rcx
    jl .mm1_j
.mm1_next_i:
    inc r12
    mov rcx, [rbp-8]          # ni
    cmp r12, rcx
    jl .mm1_i
.mm1_done:

    # ============================================================
    # Step 2: F = C * D   (nj x nl = (nj x nm) * (nm x nl))
    # ============================================================
    mov r12, 0                # i (0..nj-1)
    mov rcx, [rbp-16]         # nj bound
    test rcx, rcx
    jle .mm2_done
.mm2_i:
    # rbx = C + i*nm*8
    mov rax, [rbp-40]         # nm
    imul rax, r12
    shl rax, 3
    add rax, [rbp-80]         # + C
    mov rbx, rax

    mov r13, 0                # j (0..nl-1)
    mov rax, [rbp-32]         # nl
    test rax, rax
    jle .mm2_next_i
.mm2_j:
    # r15 = D + j*8 (start of column j in D)
    lea r15, [r13*8]
    add r15, [rbp-88]         # + D
    # rcx = nl*8 (stride through D rows)
    mov rcx, [rbp-32]
    shl rcx, 3

    mov rax, rbx
    mov r14, [rbp-40]         # nm (k counter)
    xorpd xmm0, xmm0
    test r14, r14
    jle .mm2_store
.mm2_k:
    movsd xmm1, [rax]
    add rax, 8
    movsd xmm2, [r15]
    add r15, rcx
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    dec r14
    jne .mm2_k
.mm2_store:
    # F[i*nl + j] = xmm0
    mov rax, [rbp-32]         # nl
    imul rax, r12
    add rax, r13
    shl rax, 3
    add rax, [rbp-72]         # + F
    movsd [rax], xmm0

    inc r13
    mov rcx, [rbp-32]         # nl
    cmp r13, rcx
    jl .mm2_j
.mm2_next_i:
    inc r12
    mov rcx, [rbp-16]         # nj
    cmp r12, rcx
    jl .mm2_i
.mm2_done:

    # ============================================================
    # Step 3: G = E * F   (ni x nl = (ni x nj) * (nj x nl))
    # ============================================================
    mov r12, 0                # i (0..ni-1)
    mov rcx, [rbp-8]          # ni bound
    test rcx, rcx
    jle .mm3_done
.mm3_i:
    # rbx = E + i*nj*8
    mov rax, [rbp-16]         # nj
    imul rax, r12
    shl rax, 3
    add rax, [rbp-48]         # + E
    mov rbx, rax

    mov r13, 0                # j (0..nl-1)
    mov rax, [rbp-32]         # nl
    test rax, rax
    jle .mm3_next_i
.mm3_j:
    # r15 = F + j*8 (start of column j in F)
    lea r15, [r13*8]
    add r15, [rbp-72]         # + F
    # rcx = nl*8 (stride through F rows)
    mov rcx, [rbp-32]
    shl rcx, 3

    mov rax, rbx
    mov r14, [rbp-16]         # nj (k counter)
    xorpd xmm0, xmm0
    test r14, r14
    jle .mm3_store
.mm3_k:
    movsd xmm1, [rax]
    add rax, 8
    movsd xmm2, [r15]
    add r15, rcx
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    dec r14
    jne .mm3_k
.mm3_store:
    # G[i*nl + j] = xmm0
    mov rax, [rbp-32]         # nl
    imul rax, r12
    add rax, r13
    shl rax, 3
    add rax, [rbp-96]         # + G
    movsd [rax], xmm0

    inc r13
    mov rcx, [rbp-32]         # nl
    cmp r13, rcx
    jl .mm3_j
.mm3_next_i:
    inc r12
    mov rcx, [rbp-8]          # ni
    cmp r12, rcx
    jl .mm3_i
.mm3_done:

    leave
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
