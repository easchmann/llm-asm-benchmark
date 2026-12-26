.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before pushing callee-saved registers
    movq 8(%rsp), %r10          # r10 = r

    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Register assignment:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    # rax = i (outer loop index)
    # rbx = loop counter (m/4 or remainder)
    # r11 = j (element index for inner loop)
    # r12 = A_row pointer (A + i*m*8)
    # ymm0 = broadcast r[i]
    # ymm1 = q_acc vector
    # ymm2, ymm3, ymm4 = temporaries
    # xmm5 = q_rem scalar

    # --- Initialize s[0..m-1] = 0 ---
    vxorpd %ymm0, %ymm0, %ymm0       # zero vector
    movq %rdi, %rbx                  # rbx = m
    shrq $2, %rbx                    # rbx = m/4 (vector count)
    xorq %r11, %r11                  # r11 = element index j = 0
    testq %rbx, %rbx
    jz init_s_remainder
init_s_vector_loop:
    vmovupd %ymm0, (%rcx, %r11, 8)   # store 4 zeros to s[j]
    addq $4, %r11
    decq %rbx
    jnz init_s_vector_loop

init_s_remainder:
    movq %rdi, %rbx
    andq $3, %rbx                    # rbx = m % 4
    testq %rbx, %rbx
    jz outer_loop_start
init_s_scalar_loop:
    movq $0, (%rcx, %r11, 8)         # store scalar zero
    addq $1, %r11
    decq %rbx
    jnz init_s_scalar_loop

outer_loop_start:
    xorq %rax, %rax                  # i = 0

outer_loop:
    cmpq %rsi, %rax
    jge done                         # if i >= n, done

    # Compute A_row = A + i * m * 8
    movq %rax, %r12
    imulq %rdi, %r12                 # r12 = i * m
    leaq (%rdx, %r12, 8), %r12       # r12 = A + i*m*8

    # Load r[i] and broadcast to ymm0
    vmovsd (%r10, %rax, 8), %xmm0    # load r[i] (low 64 of xmm0)
    vbroadcastsd %xmm0, %ymm0        # ymm0 = {r[i], r[i], r[i], r[i]}

    # Initialize q_acc vector (ymm1) and q_rem scalar (xmm5) to zero
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %xmm5, %xmm5, %xmm5

    # Inner vector loop over j (chunks of 4)
    movq %rdi, %rbx
    shrq $2, %rbx                    # rbx = m/4
    xorq %r11, %r11                  # j = 0
    testq %rbx, %rbx
    jz inner_remainder
inner_vector_loop:
    # Load A[j..j+3] and p[j..j+3]
    vmovupd (%r12, %r11, 8), %ymm2   # A_row elements
    vmovupd (%r9, %r11, 8), %ymm3    # p elements

    # q_acc += A * p
    vmulpd %ymm2, %ymm3, %ymm4       # ymm4 = A * p
    vaddpd %ymm4, %ymm1, %ymm1       # ymm1 += ymm4

    # s[j..j+3] += r[i] * A[j..j+3]
    vmulpd %ymm0, %ymm2, %ymm4       # ymm4 = r[i] * A
    vaddpd (%rcx, %r11, 8), %ymm4, %ymm4 # ymm4 += s[j..j+3]
    vmovupd %ymm4, (%rcx, %r11, 8)   # store s[j..j+3]

    addq $4, %r11
    decq %rbx
    jnz inner_vector_loop

inner_remainder:
    # Remainder elements (m % 4)
    movq %rdi, %rbx
    subq %r11, %rbx                  # rbx = m - j (remainder count)
    testq %rbx, %rbx
    jz horizontal_sum
inner_scalar_loop:
    vmovsd (%r12, %r11, 8), %xmm2    # A_elem
    vmovsd (%r9, %r11, 8), %xmm3     # p_elem

    # q_rem += A_elem * p_elem
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5

    # s[j] += r[i] * A_elem
    vmulsd %xmm0, %xmm2, %xmm4       # r[i] * A_elem (xmm0 has r[i] in low lane)
    vaddsd (%rcx, %r11, 8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx, %r11, 8)

    addq $1, %r11
    decq %rbx
    jnz inner_scalar_loop

horizontal_sum:
    # Horizontal sum of ymm1 (4 doubles) + xmm5 -> q[i]
    vextractf128 $1, %ymm1, %xmm2    # xmm2 = high 128 bits of ymm1
    vaddpd %xmm2, %xmm1, %xmm1       # xmm1 = low+high (2 doubles)
    vhaddpd %xmm1, %xmm1, %xmm1      # xmm1 = [sum, sum]
    vmovsd %xmm1, %xmm2              # xmm2 = sum (low 64)
    vaddsd %xmm5, %xmm2, %xmm2       # add scalar remainder
    vmovsd %xmm2, (%r8, %rax, 8)     # store q[i]

    # Next i
    addq $1, %rax
    jmp outer_loop

done:
    popq %r12
    popq %rbx
    ret
.size bicg, .-bicg
