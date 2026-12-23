.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack
    mov r10, [rsp+8]        # r10 = r
    # Save callee-saved registers
    push r12
    push rbx

    # Register assignment:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    # rax = i (outer loop index)
    # rbx = loop counter (m/4 or remainder)
    # r11 = vector index / element index
    # r12 = A_row pointer (A + i*m*8)
    # ymm0 = broadcast r[i]
    # ymm1 = q_acc vector
    # ymm2, ymm3, ymm4, ymm5 = temporaries
    # xmm5 = q_rem scalar

    # Initialize s to zero
    vxorpd ymm0, ymm0, ymm0       # zero vector
    xor r11, r11                  # j = 0
    mov rbx, rdi
    shr rbx, 2                    # rbx = m/4 (number of vectors)
    test rbx, rbx
    jz init_s_remainder
init_s_vector:
    vmovupd [rcx + r11*32], ymm0  # store 4 zeros
    inc r11
    dec rbx
    jnz init_s_vector
init_s_remainder:
    mov rbx, rdi
    and rbx, 3                    # rbx = m % 4
    test rbx, rbx
    jz outer_loop_start
    # r11 now holds m_vec (number of vectors processed), element index = r11*4
    lea r11, [r11*4]              # r11 = element index for remainder
init_s_scalar:
    mov qword [rcx + r11*8], 0
    inc r11
    dec rbx
    jnz init_s_scalar

outer_loop_start:
    xor rax, rax                  # i = 0
outer_loop:
    cmp rax, rsi
    jge done

    # Compute A_row = A + i*m*8
    mov r12, rax
    imul r12, rdi                 # r12 = i * m
    lea r12, [rdx + r12*8]        # r12 = A + i*m*8

    # Load r[i] and broadcast
    vmovsd xmm1, [r10 + rax*8]    # load r[i]
    vbroadcastsd ymm0, xmm1       # ymm0 = {r[i], r[i], r[i], r[i]}

    # Initialize q_acc vector to zero
    vxorpd ymm1, ymm1, ymm1

    # Vector loop over j (chunks of 4)
    mov rbx, rdi
    shr rbx, 2                    # rbx = m/4
    xor r11, r11                  # vector index = 0
    test rbx, rbx
    jz inner_remainder
inner_vector_loop:
    # Load A[4] and p[4]
    vmovupd ymm2, [r12 + r11*32]  # A row elements
    vmovupd ymm3, [r9 + r11*32]   # p elements
    # q_acc += A * p
    vmulpd ymm4, ymm2, ymm3
    vaddpd ymm1, ymm1, ymm4
    # s += r[i] * A
    vmulpd ymm4, ymm0, ymm2       # r[i] * A
    vmovupd ymm5, [rcx + r11*32]  # load s[4]
    vaddpd ymm5, ymm5, ymm4
    vmovupd [rcx + r11*32], ymm5  # store s[4]
    inc r11
    dec rbx
    jnz inner_vector_loop

inner_remainder:
    # Remainder elements
    # r11 = number of vectors processed, so element index = r11*4
    lea r11, [r11*4]              # element index
    mov rbx, rdi
    sub rbx, r11                  # rbx = remainder count
    test rbx, rbx
    jz horizontal_sum
    vxorpd xmm5, xmm5, xmm5       # q_rem = 0
inner_scalar_loop:
    vmovsd xmm2, [r12 + r11*8]    # A_elem
    vmovsd xmm3, [r9 + r11*8]     # p_elem
    vmulsd xmm4, xmm2, xmm3       # A_elem * p_elem
    vaddsd xmm5, xmm5, xmm4       # accumulate q_rem
    # s update
    vmulsd xmm4, xmm0, xmm2       # r[i] * A_elem (xmm0 has r[i] in low 64)
    vaddsd xmm4, [rcx + r11*8], xmm4
    vmovsd [rcx + r11*8], xmm4
    inc r11
    dec rbx
    jnz inner_scalar_loop

horizontal_sum:
    # Horizontal sum of ymm1 (4 doubles) + xmm5
    vextractf128 xmm2, ymm1, 1    # high 128 bits
    vaddpd xmm1, xmm1, xmm2       # add low and high -> 2 doubles
    vhaddpd xmm1, xmm1, xmm1      # horizontal add -> both lanes = sum
    vmovsd xmm2, xmm1             # extract sum
    vaddsd xmm2, xmm2, xmm5       # add remainder
    vmovsd [r8 + rax*8], xmm2     # store q[i]

    # Next i
    inc rax
    jmp outer_loop

done:
    pop rbx
    pop r12
    ret
.size bicg, .-bicg
