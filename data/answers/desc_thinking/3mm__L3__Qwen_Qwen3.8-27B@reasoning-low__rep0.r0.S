    .text
    .globl mm3

mm3:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    sub rsp, 48

    # Save sizes and E pointer to local stack
    mov [rsp+0],  rdi      # ni
    mov [rsp+8],  rsi      # nj
    mov [rsp+16], rdx      # nk
    mov [rsp+24], rcx      # nl
    mov [rsp+32], r8       # nm
    mov [rsp+40], r9       # E

    # Load matrix pointers from original stack args
    mov rbx, [rsp+104]    # A
    mov r12, [rsp+112]    # B
    mov r13, [rsp+120]    # F
    mov r14, [rsp+128]    # C
    mov r15, [rsp+136]    # D
    mov rbp, [rsp+144]    # G

    # E = A * B : matmul(ni, nj, nk, A, B, E)
    mov rdi, [rsp+0]
    mov rsi, [rsp+8]
    mov rdx, [rsp+16]
    mov rcx, rbx
    mov r8,  r12
    mov r9,  [rsp+40]
    call L_matmul

    # F = C * D : matmul(nj, nl, nm, C, D, F)
    mov rdi, [rsp+8]
    mov rsi, [rsp+24]
    mov rdx, [rsp+32]
    mov rcx, r14
    mov r8,  r15
    mov r9,  r13
    call L_matmul

    # G = E * F : matmul(ni, nl, nj, E, F, G)
    mov rdi, [rsp+0]
    mov rsi, [rsp+24]
    mov rdx, [rsp+8]
    mov rcx, [rsp+40]
    mov r8,  r13
    mov r9,  rbp
    call L_matmul

    add rsp, 48
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

# L_matmul: C = A * B
#   rdi = m (rows of A / rows of C)
#   rsi = n (cols of B / cols of C)
#   rdx = k (inner dimension)
#   rcx = A (m x k, row-major)
#   r8  = B (k x n, row-major)
#   r9  = C (m x n, row-major)
L_matmul:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    xor r12, r12              # i = 0
L_i_loop:
    cmp r12, rdi              # i < m?
    jge L_i_done

    # r13 = &A[i][0] = A + i*k
    mov rax, r12
    imul rax, rdx
    lea r13, [rcx + rax*8]

    # r14 = &C[i][0] = C + i*n
    mov rax, r12
    imul rax, rsi
    lea r14, [r9 + rax*8]

    xor r15, r15              # j = 0
L_j_loop:
    cmp r15, rsi              # j < n?
    jge L_j_done

    # Prepare pointers for inner loop
    # rbx = &B[0][j] = B + j, will advance by n each step
    lea rbx, [r8 + r15*8]
    # rax = &A[i][0], will advance by 1 each step
    mov rax, r13

    xorpd xmm0, xmm0          # accumulator = 0.0
    mov rbp, rdx              # p counter = k

L_p_loop:
    movsd xmm1, [rax]         # A[i][p]
    movsd xmm2, [rbx]         # B[p][j]
    mulsd xmm1, xmm2          # A[i][p] * B[p][j]
    addsd xmm0, xmm1          # accumulate
    add rax, 8                # next A element
    lea rbx, [rbx + rsi*8]   # next B element (stride = n)
    dec rbp
    jnz L_p_loop

    movsd [r14 + r15*8], xmm0 # C[i][j] = accumulated sum

    inc r15
    jmp L_j_loop
L_j_done:
    inc r12
    jmp L_i_loop
L_i_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

    .section .note.GNU-stack,"",@progbits
