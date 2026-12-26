.text
.globl syrk
.type syrk, @function
.align 16
syrk:
    # Save callee-saved registers
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    # Arguments (System V AMD64):
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    mov r14, rdi        # n
    mov r15, rsi        # m
    mov r12, rdx        # C
    mov r13, rcx        # A

    # Save alpha, beta in caller-saved XMM registers
    vmovsd xmm5, xmm0   # alpha
    vmovsd xmm6, xmm1   # beta

    # Compute row strides: C_stride = n * 8, A_stride = m * 8
    mov rax, r14
    shl rax, 3          # n * 8
    mov rdi, rax        # rdi = C_stride
    mov rax, r15
    shl rax, 3          # m * 8
    mov rsi, rax        # rsi = A_stride

    # Outer loop over i (0 .. n-1)
    xor rbx, rbx        # i = 0
.loop_i:
    cmp rbx, r14
    jge .end_i

    # C_i = C + i * C_stride
    mov rax, rbx
    imul rax, rdi
    add rax, r12        # rax = &C[i][0]

    # A_i = A + i * A_stride
    mov rcx, rbx
    imul rcx, rsi
    add rcx, r13        # rcx = &A[i][0]

    # Inner loop over j (0 .. i)
    xor rbp, rbp        # j = 0
.loop_j:
    cmp rbp, rbx
    jg .end_j

    # Address of C[i][j]
    lea rdx, [rax + rbp*8]

    # Address of A_j = A + j * A_stride
    mov r8, rbp
    imul r8, rsi
    add r8, r13         # r8 = &A[j][0]

    # Dot product of A_i (rcx) and A_j (r8) of length m (r15)
    vxorpd ymm0, ymm0, ymm0   # accumulator
    xor r9, r9                # k = 0

    # Vectorized loop (4 doubles per iteration)
    mov r10, r15
    sub r10, 4
    jl .horizontal_sum        # if m < 4, skip vector loop
.vector_loop:
    vmovupd ymm1, [rcx + r9*8]
    vmovupd ymm2, [r8 + r9*8]
    vmulpd ymm1, ymm1, ymm2   # ymm1 = A_i[k:k+4] * A_j[k:k+4]
    vaddpd ymm0, ymm0, ymm1   # accumulate
    add r9, 4
    cmp r9, r10
    jle .vector_loop

.horizontal_sum:
    # Horizontal sum of ymm0 (4 doubles) into xmm4
    vextractf128 xmm4, ymm0, 1
    vaddpd xmm0, xmm0, xmm4
    vhaddpd xmm0, xmm0, xmm0
    vmovsd xmm4, xmm0            # xmm4 = sum of vector part

    # Scalar remainder loop
    cmp r9, r15
    jge .dot_done
.scalar_loop:
    movsd xmm3, [rcx + r9*8]
    mulsd xmm3, [r8 + r9*8]
    addsd xmm4, xmm3
    inc r9
    cmp r9, r15
    jl .scalar_loop

.dot_done:
    # Update C[i][j] = beta * C[i][j] + alpha * dot
    movsd xmm0, [rdx]        # load C[i][j]
    mulsd xmm0, xmm6         # beta * C
    mulsd xmm4, xmm5         # alpha * dot
    addsd xmm0, xmm4
    movsd [rdx], xmm0        # store

    # Next j
    inc rbp
    jmp .loop_j

.end_j:
    # Next i
    inc rbx
    jmp .loop_i

.end_i:
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size syrk, .-syrk
