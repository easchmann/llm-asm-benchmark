    .text
    .globl mm2
mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    mov %rcx, %r15        # r15 = nl
    movsd %r8, %xmm0      # xmm0 = alpha
    movsd %r9, %xmm1      # xmm1 = beta

    # Load pointer arguments from stack
    mov 8(%rbp), %rsi     # rsi = tmp
    mov 16(%rbp), %rax    # rax = A
    mov 24(%rbp), %rbx    # rbx = B
    mov 32(%rbp), %rcx    # rcx = C
    mov 40(%rbp), %rdx    # rdx = D

    # ===== Phase 1: tmp = alpha * A * B =====
    xor %rdi, %rdi           # i = 0
.Li1:
    # A_row = A + i * nk * 8
    mov %rdi, %r10
    imul %r14, %r10
    lea (%rax, %r10, 8), %r10   # r10 = &A[i][0]

    xor %r8, %r8             # j = 0
.Lj1:
    # B_col_start = B + j * 8
    lea (%rbx, %r8, 8), %r11  # r11 = &B[0][j]

    # k loop
    xor %r9, %r9             # k = 0
    xorpd %xmm2, %xmm2       # acc = 0.0
.Lk1:
    movsd (%r10), %xmm3      # xmm3 = A[i][k]
    mulsd %xmm0, %xmm3       # xmm3 = alpha * A[i][k]
    mulsd (%r11), %xmm3      # xmm3 = (alpha * A[i][k]) * B[k][j]
    addsd %xmm3, %xmm2       # acc += (alpha * A[i][k]) * B[k][j]

    add $8, %r10             # &A[i][k+1]
    lea (%r11, %r13, 8), %r11  # &B[k+1][j] (stride = nj*8)

    inc %r9
    cmp %r14, %r9            # k < nk?
    jne .Lk1

    # Store tmp[i][j] = acc
    mov %rdi, %r10
    imul %r13, %r10
    add %r8, %r10
    lea (%rsi, %r10, 8), %r10
    movsd %xmm2, (%r10)

    inc %r8
    cmp %r13, %r8            # j < nj?
    jne .Lj1

    inc %rdi
    cmp %r12, %rdi           # i < ni?
    jne .Li1

    # ===== Phase 2: D = beta * D + tmp * C =====
    xor %rdi, %rdi           # i = 0
.Li2:
    # tmp_row = tmp + i * nj * 8
    mov %rdi, %r10
    imul %r13, %r10
    lea (%rsi, %r10, 8), %r10   # r10 = &tmp[i][0]

    xor %r8, %r8             # j = 0
.Lj2:
    # &D[i][j] = D + (i*nl + j)*8
    mov %rdi, %rax
    imul %r15, %rax
    add %r8, %rax
    lea (%rdx, %rax, 8), %rax  # rax = &D[i][j]

    # Load D[i][j] * beta into accumulator
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2       # xmm2 = D[i][j] * beta

    # C_col_start = C + j * 8
    lea (%rcx, %r8, 8), %r11  # r11 = &C[0][j]

    # k loop (over nj)
    xor %r9, %r9             # k = 0
.Lk2:
    movsd (%r10), %xmm3      # xmm3 = tmp[i][k]
    mulsd (%r11), %xmm3      # xmm3 = tmp[i][k] * C[k][j]
    addsd %xmm3, %xmm2       # acc += tmp[i][k] * C[k][j]

    add $8, %r10             # &tmp[i][k+1]
    lea (%r11, %r15, 8), %r11  # &C[k+1][j] (stride = nl*8)

    inc %r9
    cmp %r13, %r9            # k < nj?
    jne .Lk2

    # Store D[i][j]
    movsd %xmm2, (%rax)

    inc %r8
    cmp %r15, %r8            # j < nl?
    jne .Lj2

    inc %rdi
    cmp %r12, %rdi           # i < ni?
    jne .Li2

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
