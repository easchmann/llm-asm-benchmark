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

    # Arguments at entry (System V AMD64 ABI):
    # Integer: %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=tmp, %r9=A
    # Float:   %xmm0=alpha, %xmm1=beta
    # Stack:   [rbp+8]=B, [rbp+16]=C, [rbp+24]=D

    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    mov %rcx, %r15        # r15 = nl
    mov %r8, %rbx         # rbx = tmp
    # %r9 = A (caller-saved, not clobbered since we make no calls)
    # %xmm0 = alpha, %xmm1 = beta

    # ===== Phase 1: tmp = alpha * A * B =====
    xor %rdi, %rdi           # i = 0
.Li1:
    mov %rdi, %rax
    imul %r14, %rax          # rax = i * nk (offset for A row)
    mov %rax, %rcx
    imul %r13, %rcx          # rcx = i * nj (offset for tmp row)

    xor %r8, %r8             # j = 0
.Lj1:
    xorpd %xmm2, %xmm2       # acc = 0.0

    lea (%r9, %rax, 8), %rsi   # rsi = &A[i][0]
    mov 8(%rbp), %rdx
    lea (%rdx, %r8, 8), %rdx  # rdx = &B[0][j]

    xor %r10, %r10            # k = 0
.Lk1:
    movsd (%rsi), %xmm3       # xmm3 = A[i][k]
    mulsd %xmm0, %xmm3        # xmm3 = alpha * A[i][k]
    mulsd (%rdx), %xmm3       # xmm3 = (alpha*A[i][k]) * B[k][j]
    addsd %xmm3, %xmm2        # acc += xmm3

    add $8, %rsi              # &A[i][k+1]
    lea (%rdx, %r13, 8), %rdx # &B[k+1][j] (stride = nj*8)

    inc %r10
    cmp %r14, %r10
    jne .Lk1

    # Store tmp[i][j] = acc
    mov %rcx, %rax
    add %r8, %rax
    lea (%rbx, %rax, 8), %rax
    movsd %xmm2, (%rax)

    inc %r8
    cmp %r13, %r8
    jne .Lj1

    inc %rdi
    cmp %r12, %rdi
    jne .Li1

    # ===== Phase 2: D = beta * D + tmp * C =====
    xor %rdi, %rdi           # i = 0
.Li2:
    mov %rdi, %rax
    imul %r13, %rax          # rax = i * nj (offset for tmp row)

    xor %r8, %r8             # j = 0
.Lj2:
    mov %rdi, %rcx
    imul %r15, %rcx          # rcx = i * nl
    add %r8, %rcx            # rcx = i * nl + j
    mov 24(%rbp), %r10
    lea (%r10, %rcx, 8), %r10  # r10 = &D[i][j]

    # Load D[i][j] * beta into accumulator
    movsd (%r10), %xmm2
    mulsd %xmm1, %xmm2       # xmm2 = beta * D[i][j]

    lea (%rbx, %rax, 8), %rsi   # rsi = &tmp[i][0]
    mov 16(%rbp), %rdx
    lea (%rdx, %r8, 8), %rdx   # rdx = &C[0][j]

    xor %r11, %r11            # k = 0
.Lk2:
    movsd (%rsi), %xmm3       # xmm3 = tmp[i][k]
    mulsd (%rdx), %xmm3       # xmm3 = tmp[i][k] * C[k][j]
    addsd %xmm3, %xmm2        # acc += xmm3

    add $8, %rsi              # &tmp[i][k+1]
    lea (%rdx, %r15, 8), %rdx # &C[k+1][j] (stride = nl*8)

    inc %r11
    cmp %r13, %r11
    jne .Lk2

    # Store D[i][j]
    movsd %xmm2, (%r10)

    inc %r8
    cmp %r15, %r8
    jne .Lj2

    inc %rdi
    cmp %r12, %rdi
    jne .Li2

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
