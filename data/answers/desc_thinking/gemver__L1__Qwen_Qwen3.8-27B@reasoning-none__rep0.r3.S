	.text
	.globl gemver
	.type gemver, @function

gemver:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8  = v1
    # r9  = u2
    # stack: [rsp+0] = v2
    #        [rsp+8] = w
    #        [rsp+16] = x
    #        [rsp+24] = y
    #        [rsp+32] = z

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    sub $16, %rsp

    # Save arguments to safe registers
    mov %rdi, %r10          # r10 = n
    movsd %xmm0, -16(%rbp) # save alpha
    movsd %xmm1, -8(%rbp)  # save beta
    mov %rdx, %r11          # r11 = A
    mov %rcx, %r12          # r12 = u1
    mov %r8, %r13           # r13 = v1
    mov %r9, %r14           # r14 = u2
    mov 8(%rbp), %r15       # r15 = v2
    mov 16(%rbp), %rbx      # rbx = w
    mov 24(%rbp), %rcx      # rcx = x
    mov 32(%rbp), %r8       # r8  = y
    mov 40(%rbp), %r9       # r9  = z

    # ---- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----
    # r10 = n, r11 = A, r12 = u1, r13 = v1, r14 = u2, r15 = v2
    xor %rax, %rax          # i
.Lstep1_i:
    cmp %r10, %rax
    jge .Lstep1_done

    movsd (%r12, %rax, 8), %xmm6    # u1[i]
    movsd (%r14, %rax, 8), %xmm7    # u2[i]

    # Compute row base: A + i*n
    mov %rax, %rdx
    imul %r10, %rdx
    lea (%r11, %rdx, 8), %rdx       # rdx = &A[i][0]

    xor %r8, %r8              # j
.Lstep1_j:
    cmp %r10, %r8
    jge .Lstep1_next_i

    movsd (%r13, %r8, 8), %xmm0     # v1[j]
    movsd (%r15, %r8, 8), %xmm1     # v2[j]

    # temp = u1[i]*v1[j] + u2[i]*v2[j]
    movapd %xmm6, %xmm2
    mulsd %xmm0, %xmm2
    movapd %xmm7, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2

    # A[i][j] += temp
    movsd (%rdx, %r8, 8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rdx, %r8, 8)

    inc %r8
    jmp .Lstep1_j
.Lstep1_next_i:
    inc %rax
    jmp .Lstep1_i
.Lstep1_done:

    # ---- Step 2: x[i] += beta * sum_j A[j][i]*y[j] ----
    # r11 = A, r10 = n, rcx = x, r8 = y
    movsd -8(%rbp), %xmm1         # beta

    xor %rax, %rax                # i
.Lstep2_i:
    cmp %r10, %rax
    jge .Lstep2_done

    xorpd %xmm6, %xmm6            # sum = 0

    xor %r12, %r12                # j
.Lstep2_j:
    cmp %r10, %r12
    jge .Lstep2_j_done

    # A[j][i] = A[j*n + i]
    mov %r12, %rdx
    imul %r10, %rdx
    add %rax, %rdx

    movsd (%r11, %rdx, 8), %xmm0    # A[j][i]
    movsd (%r8, %r12, 8), %xmm2     # y[j]

    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm6

    inc %r12
    jmp .Lstep2_j
.Lstep2_j_done:

    mulsd %xmm1, %xmm6              # beta * sum
    movsd (%rcx, %rax, 8), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, (%rcx, %rax, 8)    # x[i] +=

    inc %rax
    jmp .Lstep2_i
.Lstep2_done:

    # ---- Step 3: x[i] += z[i] ----
    # rcx = x, r9 = z
    xor %rax, %rax
.Lstep3:
    cmp %r10, %rax
    jge .Lstep3_done

    movsd (%r9, %rax, 8), %xmm6
    movsd (%rcx, %rax, 8), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%rcx, %rax, 8)

    inc %rax
    jmp .Lstep3
.Lstep3_done:

    # ---- Step 4: w[i] += alpha * sum_j A[i][j]*x[j] ----
    # r11 = A, rcx = x, rbx = w, r10 = n
    movsd -16(%rbp), %xmm1           # alpha

    xor %rax, %rax                  # i
.Lstep4_i:
    cmp %r10, %rax
    jge .Lstep4_done

    mov %rax, %rdx
    imul %r10, %rdx
    lea (%r11, %rdx, 8), %rdx       # &A[i][0]

    xorpd %xmm6, %xmm6              # sum = 0

    xor %r12, %r12                  # j
.Lstep4_j:
    cmp %r10, %r12
    jge .Lstep4_j_done

    movsd (%rdx, %r12, 8), %xmm0     # A[i][j]
    movsd (%rcx, %r12, 8), %xmm2     # x[j]

    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm6

    inc %r12
    jmp .Lstep4_j
.Lstep4_j_done:

    mulsd %xmm1, %xmm6              # alpha * sum
    movsd (%rbx, %rax, 8), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, (%rbx, %rax, 8)    # w[i] +=

    inc %rax
    jmp .Lstep4_i
.Lstep4_done:

    # Epilogue
    add $16, %rsp
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
