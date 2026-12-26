.globl mm2
.type mm2, @function

.text

mm2:
    # Save callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8

    # Save nl on stack (will be clobbered in Part 1)
    mov [rsp], rcx

    # Set up base pointers for Part 1
    # r12 = tmp, r13 = A, r14 = B
    mov r12, r8
    mov r13, r9
    mov r14, [rsp+64]       # B

    # ===== PART 1: tmp = alpha * A * B =====
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha
    # r12=tmp, r13=A, r14=B

    # Precompute B_stride = nj * 8
    mov r11, rsi
    shl r11, 3

    xor rax, rax            # i = 0
.Lp1_i:
        # tmp_row_ptr = tmp + i * nj * 8
        mov r10, rax
        imul r10, rsi
        shl r10, 3
        add r10, r12

        # j loop
        xor r8, r8          # j = 0
.Lp1_j:
        # B_col_ptr = B + j * 8
        mov rcx, r8
        shl rcx, 3
        add rcx, r14

        # A_ptr = A + i * nk * 8
        mov r9, rax
        imul r9, rdx
        shl r9, 3
        add r9, r13

        # k loop (count down from nk)
        mov r15, rdx
        xorpd xmm2, xmm2
.Lp1_k:
        movsd xmm3, [r9]
        movsd xmm4, [rcx]
        mulsd xmm3, xmm4
        addsd xmm2, xmm3
        add r9, 8
        add rcx, r11
        dec r15
        jnz .Lp1_k

        # tmp[i][j] = alpha * sum
        mulsd xmm2, xmm0
        movsd [r10], xmm2
        add r10, 8

        inc r8
        cmp r8, rsi
        jne .Lp1_j

        inc rax
        cmp rax, rdi
        jne .Lp1_i

    # ===== PART 2: D = beta * D + tmp * C =====
    # Reload C, D, nl
    mov r15, [rsp+72]       # C
    mov rbx, [rsp+80]       # D
    mov rcx, [rsp]          # nl

    # Precompute C_stride = nl * 8
    mov r11, rcx
    shl r11, 3

    xor rax, rax            # i = 0
.Lp2_i:
        # tmp_row_base = tmp + i * nj * 8
        mov r9, rax
        imul r9, rsi
        shl r9, 3
        add r9, r12

        # D_row_ptr = D + i * nl * 8
        mov rbp, rax
        imul rbp, rcx
        shl rbp, 3
        add rbp, rbx

        # j loop
        xor r8, r8          # j = 0
.Lp2_j:
        # C_ptr = C + j * 8
        mov r13, r8
        shl r13, 3
        mov r10, r15
        add r10, r13

        # val = beta * D[i][j]
        movsd xmm2, [rbp]
        mulsd xmm2, xmm1

        # k loop (count down from nj)
        mov r13, r9         # tmp_ptr = &tmp[i][0]
        mov r14, rsi        # k = nj
.Lp2_k:
        movsd xmm3, [r13]
        movsd xmm4, [r10]
        mulsd xmm3, xmm4
        addsd xmm2, xmm3
        add r13, 8
        add r10, r11
        dec r14
        jnz .Lp2_k

        # D[i][j] = val
        movsd [rbp], xmm2
        add rbp, 8

        inc r8
        cmp r8, rcx
        jne .Lp2_j

        inc rax
        cmp rax, rdi
        jne .Lp2_i

    # Epilogue
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size mm2, .-mm2
