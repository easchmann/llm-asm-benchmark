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

    # Save arguments into callee-saved registers / stack
    mov %rdi, %r12              # r12 = n
    mov %rdx, %r13              # r13 = A
    mov %rcx, %r14              # r14 = u1
    # r8 = v1, r9 = u2 (still in caller-saved regs)
    mov 16(%rbp), %r15          # r15 = v2
    mov 24(%rbp), %rbx          # rbx = w
    movsd %rsd1, -48(%rbp)     # alpha
    movsd %rsd2, -56(%rbp)     # beta

    # ===== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] =====
    xor %r10, %r10
.Lstep1_outer:
    cmp %r12, %r10
    jae .Lstep1_done

    movsd (%r14, %r10, 8), %xmm0    # u1[i]
    movsd (%r9, %r10, 8), %xmm1     # u2[i]

    mov %r12, %rax
    imul %r10, %rax
    lea (%r13, %rax, 8), %r11       # &A[i*n]

    xor %rcx, %rcx
.Lstep1_inner:
    cmp %r12, %rcx
    jae .Lstep1_inner_done

    movsd (%r8, %rcx, 8), %xmm2     # v1[j]
    mulsd %xmm0, %xmm2              # u1[i]*v1[j]
    movsd (%r15, %rcx, 8), %xmm3    # v2[j]
    mulsd %xmm1, %xmm3              # u2[i]*v2[j]
    addsd %xmm3, %xmm2
    addsd %xmm2, (%r11, %rcx, 8)

    inc %rcx
    jmp .Lstep1_inner
.Lstep1_inner_done:
    inc %r10
    jmp .Lstep1_outer
.Lstep1_done:

    # ===== Step 2: x[i] += beta * sum_j A[j*n+i] * y[j] =====
    mov 32(%rbp), %rcx             # rcx = x
    mov 40(%rbp), %r8              # r8 = y
    mov %r12, %rax
    shl $3, %rax                   # rax = n*8 (byte stride for column traversal)

    xor %r10, %r10
.Lstep2_outer:
    cmp %r12, %r10
    jae .Lstep2_done

    pxor %xmm0, %xmm0
    lea (%r13, %r10, 8), %r9      # r9 = A + i*8 (start of column i)
    xor %r11, %r11

.Lstep2_inner:
    cmp %r12, %r11
    jae .Lstep2_inner_done

    movsd (%r9), %xmm1
    mulsd (%r8, %r11, 8), %xmm1
    addsd %xmm1, %xmm0

    add %rax, %r9                  # advance to next row (stride n*8)
    inc %r11
    jmp .Lstep2_inner
.Lstep2_inner_done:

    movsd -56(%rbp), %xmm1         # beta
    mulsd %xmm0, %xmm1
    addsd %xmm1, (%rcx, %r10, 8)

    inc %r10
    jmp .Lstep2_outer
.Lstep2_done:

    # ===== Step 3: x[i] += z[i] =====
    mov 32(%rbp), %rcx             # x
    mov 48(%rbp), %r8              # z
    xor %r10, %r10
.Lstep3:
    cmp %r12, %r10
    jae .Lstep3_done
    movsd (%r8, %r10, 8), %xmm0
    addsd %xmm0, (%rcx, %r10, 8)
    inc %r10
    jmp .Lstep3
.Lstep3_done:

    # ===== Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j] =====
    mov 32(%rbp), %r8              # r8 = x
    # rbx = w

    xor %r10, %r10
.Lstep4_outer:
    cmp %r12, %r10
    jae .Lstep4_done

    pxor %xmm0, %xmm0
    mov %r12, %rax
    imul %r10, %rax
    lea (%r13, %rax, 8), %r9      # &A[i*n]
    xor %r11, %r11

.Lstep4_inner:
    cmp %r12, %r11
    jae .Lstep4_inner_done

    movsd (%r9, %r11, 8), %xmm1
    mulsd (%r8, %r11, 8), %xmm1
    addsd %xmm1, %xmm0

    inc %r11
    jmp .Lstep4_inner
.Lstep4_inner_done:

    movsd -48(%rbp), %xmm1         # alpha
    mulsd %xmm0, %xmm1
    addsd %xmm1, (%rbx, %r10, 8)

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
