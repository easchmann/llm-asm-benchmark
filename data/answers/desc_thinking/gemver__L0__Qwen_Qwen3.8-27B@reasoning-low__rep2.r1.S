.globl gemver
.text
.type gemver, @function
.size gemver, .-gemver

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    # Arguments (System V ABI):
    # %rdi = n, %xmm0 = alpha, %xmm1 = beta
    # %rsi = A, %rdx = u1, %rcx = v1
    # %r8 = u2, %r9 = v2
    # 16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z

    # Save for later use
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = A
    movsd %xmm0, -48(%rbp)     # save alpha
    movsd %xmm1, -56(%rbp)     # save beta

    # ===== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] =====
    # %rdx=u1, %rcx=v1, %r8=u2, %r9=v2, %r12=n, %r13=A
    # Temps: %r10 (i), %r11 (j), %rax (row ptr)

    xor %r10, %r10
.Lstep1_outer:
    cmp %r12, %r10
    jae .Lstep1_done

    movsd (%rdx, %r10, 8), %xmm0    # u1[i]
    movsd (%r8, %r10, 8), %xmm1     # u2[i]

    mov %r12, %rax
    imul %r10, %rax
    lea (%r13, %rax, 8), %rax       # rax = &A[i*n]

    xor %r11, %r11
.Lstep1_inner:
    cmp %r12, %r11
    jae .Lstep1_inner_done

    movsd (%rcx, %r11, 8), %xmm2     # v1[j]
    mulsd %xmm0, %xmm2                # u1[i]*v1[j]
    movsd (%r9, %r11, 8), %xmm3      # v2[j]
    mulsd %xmm1, %xmm3                # u2[i]*v2[j]
    addsd %xmm3, %xmm2                # sum
    movsd (%rax, %r11, 8), %xmm4     # A[i*n+j]
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rax, %r11, 8)

    inc %r11
    jmp .Lstep1_inner
.Lstep1_inner_done:
    inc %r10
    jmp .Lstep1_outer
.Lstep1_done:

    # ===== Step 2: x[i] += beta * sum_j A[j*n+i] * y[j] =====
    mov 24(%rbp), %rbx         # rbx = x
    mov 32(%rbp), %rcx         # rcx = y

    mov %r12, %r14
    shl $3, %r14               # r14 = n*8 (column stride)

    xor %r10, %r10
.Lstep2_outer:
    cmp %r12, %r10
    jae .Lstep2_done

    pxor %xmm0, %xmm0          # acc = 0
    lea (%r13, %r10, 8), %r11  # &A[0][i]

    xor %r15, %r15
.Lstep2_inner:
    cmp %r12, %r15
    jae .Lstep2_inner_done

    movsd (%r11), %xmm1
    mulsd (%rcx, %r15, 8), %xmm1   # A[j][i] * y[j]
    addsd %xmm1, %xmm0

    add %r14, %r11
    inc %r15
    jmp .Lstep2_inner
.Lstep2_inner_done:

    movsd -56(%rbp), %xmm1     # beta
    mulsd %xmm0, %xmm1         # beta * acc
    movsd (%rbx, %r10, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rbx, %r10, 8)

    inc %r10
    jmp .Lstep2_outer
.Lstep2_done:

    # ===== Step 3: x[i] += z[i] =====
    mov 40(%rbp), %rcx         # rcx = z
    xor %r10, %r10
.Lstep3:
    cmp %r12, %r10
    jae .Lstep3_done
    movsd (%rcx, %r10, 8), %xmm0
    movsd (%rbx, %r10, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx, %r10, 8)
    inc %r10
    jmp .Lstep3
.Lstep3_done:

    # ===== Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j] =====
    mov 16(%rbp), %rcx         # rcx = w

    xor %r10, %r10
.Lstep4_outer:
    cmp %r12, %r10
    jae .Lstep4_done

    pxor %xmm0, %xmm0

    mov %r12, %r11
    imul %r10, %r11
    lea (%r13, %r11, 8), %r11  # &A[i*n]

    xor %r15, %r15
.Lstep4_inner:
    cmp %r12, %r15
    jae .Lstep4_inner_done

    movsd (%r11, %r15, 8), %xmm1
    mulsd (%rbx, %r15, 8), %xmm1   # A[i][j] * x[j]
    addsd %xmm1, %xmm0

    inc %r15
    jmp .Lstep4_inner
.Lstep4_inner_done:

    movsd -48(%rbp), %xmm1     # alpha
    mulsd %xmm0, %xmm1
    movsd (%rcx, %r10, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx, %r10, 8)

    inc %r10
    jmp .Lstep4_outer
.Lstep4_done:

    # Epilogue
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .note.GNU-stack,"",@progbits
