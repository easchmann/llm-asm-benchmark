.text
.globl mm2
.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11

    mov %rdi, %rbx          # rbx = ni
    mov %rsi, %r12         # r12 = nj
    mov %rdx, %r13         # r13 = nk
    mov %rcx, %r14         # r14 = nl
    mov %r8, %rsi          # rsi = tmp
    mov %r9, %rax          # rax = A
    mov %r10, %rcx         # rcx = B
    mov %r11, %rdi         # rdi = C
    mov 16(%rbp), %r15     # r15 = D
    # xmm0 = alpha, xmm1 = beta

    # ===== STEP 1: tmp = alpha * (A * B) =====
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, tmp is ni x nj

    xor %r8d, %r8d          # i = 0
L1_i:
    cmp %rbx, %r8
    jge L1_done

    xor %r9d, %r9d          # j = 0
L1_j:
    cmp %r12, %r9
    jge L1_j_done

    # acc = sum_k A[i][k] * B[k][j]
    # ptrA = A + i*nk*8
    mov %r8, %r10           # r10 = i
    mov %r13, %r11          # r11 = nk
    imul %r10, %r11         # r11 = i * nk
    lea (%rax, %r11, 8), %r10  # r10 = A + i*nk*8

    # ptrB = B + j*8
    lea (%rcx, %r9, 8), %r11   # r11 = B + j*8

    mov %r13, %rdx          # rdx = nk (loop count)
    xorpd %xmm2, %xmm2      # acc = 0

L1_k:
    mulsd (%r10), %xmm2
    add $8, %r10
    lea (%r11, %r12, 8), %r11  # r11 += nj*8
    dec %rdx
    jne L1_k

    # tmp[i][j] = alpha * acc
    mulsd %xmm0, %xmm2

    mov %r8, %r10           # r10 = i
    mov %r12, %r11          # r11 = nj
    imul %r10, %r11         # r11 = i * nj
    lea (%r11, %r9, 8), %r10  # r10 = (i*nj + j) * 8
    add %rsi, %r10          # r10 = tmp + (i*nj+j)*8
    movsd %xmm2, (%r10)

    inc %r9
    jmp L1_j
L1_j_done:
    inc %r8
    jmp L1_i
L1_done:

    # ===== STEP 2: D = tmp * C + beta * D =====
    # D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    # tmp is ni x nj, C is nj x nl, D is ni x nl

    xor %r8d, %r8d          # i = 0
L2_i:
    cmp %rbx, %r8
    jge L2_done

    xor %r9d, %r9d          # l = 0
L2_l:
    cmp %r14, %r9
    jge L2_l_done

    # acc = sum_j tmp[i][j] * C[j][l]
    # ptr_tmp = tmp + i*nj*8
    mov %r8, %r10           # r10 = i
    mov %r12, %r11          # r11 = nj
    imul %r10, %r11         # r11 = i * nj
    lea (%rsi, %r11, 8), %r10  # r10 = tmp + i*nj*8

    # ptr_C = C + l*8
    lea (%rdi, %r9, 8), %r11   # r11 = C + l*8

    mov %r12, %rdx          # rdx = nj (loop count)
    xorpd %xmm2, %xmm2      # acc = 0

L2_j:
    mulsd (%r10), %xmm2
    add $8, %r10
    lea (%r11, %r14, 8), %r11  # r11 += nl*8
    dec %rdx
    jne L2_j

    # D[i][l] = acc + beta * D[i][l]
    mov %r8, %r10           # r10 = i
    mov %r14, %r11          # r11 = nl
    imul %r10, %r11         # r11 = i * nl
    lea (%r11, %r9, 8), %r10  # r10 = (i*nl + l) * 8
    add %r15, %r10          # r10 = D + (i*nl+l)*8

    movsd (%r10), %xmm3     # xmm3 = D[i][l]
    mulsd %xmm1, %xmm3      # xmm3 *= beta
    addsd %xmm2, %xmm3      # xmm3 += acc
    movsd %xmm3, (%r10)     # D[i][l] = xmm3

    inc %r9
    jmp L2_l
L2_l_done:
    inc %r8
    jmp L2_i
L2_done:

    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
