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

    # Load and save arguments
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, stack: B, C, D
    mov %rdi, %r13         # r13 = ni
    mov %rsi, %r14         # r14 = nj
    mov %rdx, %r15         # r15 = nk
    mov %rcx, %r12         # r12 = nl
    mov %r8, %r10          # r10 = tmp
    mov %r9, %r11          # r11 = A
    mov 16(%rbp), %rbx     # rbx = B
    mov 24(%rbp), %rax     # rax = C
    mov 32(%rbp), %rdi     # rdi = D

    # ===== STEP 1: tmp = alpha * (A * B) =====
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk (row-major), B is nk x nj (row-major), tmp is ni x nj

    xor %r8d, %r8d          # i = 0
L1_i:
    cmp %r13, %r8
    jge L1_done

    xor %r9d, %r9d          # j = 0
L1_j:
    cmp %r14, %r9
    jge L1_j_done

    # ptrA = &A[i][0] = A + i*nk*8
    mov %r8, %rsi
    imul %r15, %rsi         # rsi = i * nk
    lea (%r11, %rsi, 8), %rsi  # rsi = A + i*nk*8

    # ptrB = &B[0][j] = B + j*8
    lea (%rbx, %r9, 8), %rdx    # rdx = B + j*8

    mov %r15, %rcx          # rcx = nk (inner loop count)
    xorpd %xmm2, %xmm2      # acc = 0

L1_k:
    movsd (%rsi), %xmm3     # xmm3 = A[i][k]
    mulsd (%rdx), %xmm3     # xmm3 *= B[k][j]
    addsd %xmm3, %xmm2      # acc += A[i][k] * B[k][j]
    addq $8, %rsi           # advance A pointer
    leaq (%rdx, %r14, 8), %rdx  # advance B pointer by nj*8
    dec %rcx
    jne L1_k

    # tmp[i][j] = alpha * acc
    mulsd %xmm0, %xmm2

    # Store to tmp[i][j] at offset (i*nj + j)*8
    mov %r8, %rsi
    imul %r14, %rsi         # rsi = i * nj
    leaq (%rsi, %r9, 8), %rsi  # rsi = (i*nj + j) * 8
    movsd %xmm2, (%r10, %rsi)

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
    cmp %r13, %r8
    jge L2_done

    xor %r9d, %r9d          # l = 0
L2_l:
    cmp %r12, %r9
    jge L2_l_done

    # ptr_tmp = &tmp[i][0] = tmp + i*nj*8
    mov %r8, %rsi
    imul %r14, %rsi         # rsi = i * nj
    lea (%r10, %rsi, 8), %rsi  # rsi = tmp + i*nj*8

    # ptr_C = &C[0][l] = C + l*8
    lea (%rax, %r9, 8), %rdx    # rdx = C + l*8

    mov %r14, %rcx          # rcx = nj (inner loop count)
    xorpd %xmm2, %xmm2      # acc = 0

L2_j:
    movsd (%rsi), %xmm3     # xmm3 = tmp[i][j]
    mulsd (%rdx), %xmm3     # xmm3 *= C[j][l]
    addsd %xmm3, %xmm2      # acc += tmp[i][j] * C[j][l]
    addq $8, %rsi           # advance tmp pointer
    leaq (%rdx, %r12, 8), %rdx  # advance C pointer by nl*8
    dec %rcx
    jne L2_j

    # D[i][l] = acc + beta * D[i][l]
    mov %r8, %rsi
    imul %r12, %rsi         # rsi = i * nl
    leaq (%rsi, %r9, 8), %rsi  # rsi = (i*nl + l) * 8

    movsd (%rdi, %rsi), %xmm3  # xmm3 = D[i][l]
    mulsd %xmm1, %xmm3         # xmm3 *= beta
    addsd %xmm2, %xmm3         # xmm3 += acc
    movsd %xmm3, (%rdi, %rsi)  # D[i][l] = result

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
