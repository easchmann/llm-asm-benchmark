.text
.globl mm2
.type mm2, @function
mm2:
    # System V AMD64 ABI:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, r10=B, r11=C
    # [rsp+8]=D (9th integer/pointer argument)

    mov 8(%rsp), %r12           # r12 = D (load before touching stack)

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments to persistent registers
    mov %r8, %rbx               # rbx = tmp
    mov %rdi, %r13              # r13 = ni
    mov %rsi, %r14              # r14 = nj
    mov %rdx, %r15              # r15 = nk
    mov %rcx, %r8               # r8  = nl
    # r9 = A, r10 = B, r11 = C (unchanged)
    # r12 = D (loaded above)
    # xmm0 = alpha, xmm1 = beta (unchanged)

    # ===== Phase 1: tmp = alpha * A * B =====
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # Loop vars: rdi=i, rsi=j, rdx=k

    xor %rdi, %rdi              # i = 0
.Li1:
    # rax = &A[i][0] = A + i*nk*8
    mov %rdi, %rax
    imul %r15, %rax             # rax = i * nk
    lea (%r9, %rax, 8), %rax

    xor %rsi, %rsi              # j = 0
.Lj1:
    xorpd %xmm2, %xmm2          # acc = 0.0

    # rcx = &B[0][j] = B + j*8
    lea (%r10, %rsi, 8), %rcx

    xor %rdx, %rdx              # k = 0
.Lk1:
    movsd (%rax), %xmm3         # xmm3 = A[i][k]
    mulsd %xmm0, %xmm3          # xmm3 = alpha * A[i][k]
    mulsd (%rcx), %xmm3         # xmm3 = (alpha*A[i][k]) * B[k][j]
    addsd %xmm3, %xmm2          # acc += product

    add $8, %rax                # A pointer += 8
    lea (%rcx, %r14, 8), %rcx   # B pointer += nj*8

    inc %rdx
    cmp %r15, %rdx
    jne .Lk1

    # Store tmp[i*nj + j] = acc
    mov %rdi, %rax
    imul %r14, %rax             # rax = i * nj
    add %rsi, %rax              # rax = i*nj + j
    lea (%rbx, %rax, 8), %rax
    movsd %xmm2, (%rax)

    inc %rsi
    cmp %r14, %rsi
    jne .Lj1

    inc %rdi
    cmp %r13, %rdi
    jne .Li1

    # ===== Phase 2: D = beta * D + tmp * C =====
    # D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    # Loop vars: rdi=i, rsi=j, rdx=k

    xor %rdi, %rdi              # i = 0
.Li2:
    xor %rsi, %rsi              # j = 0
.Lj2:
    # rax = &D[i][j] = D + (i*nl + j)*8
    mov %rdi, %rax
    imul %r8, %rax              # rax = i * nl
    add %rsi, %rax              # rax = i*nl + j
    lea (%r12, %rax, 8), %rax

    # acc = beta * D[i][j]
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2

    # rax = &tmp[i][0] = tmp + i*nj*8
    mov %rdi, %rax
    imul %r14, %rax             # rax = i * nj
    lea (%rbx, %rax, 8), %rax

    # rcx = &C[0][j] = C + j*8
    lea (%r11, %rsi, 8), %rcx

    xor %rdx, %rdx              # k = 0
.Lk2:
    movsd (%rax), %xmm3         # xmm3 = tmp[i][k]
    mulsd (%rcx), %xmm3         # xmm3 = tmp[i][k] * C[k][j]
    addsd %xmm3, %xmm2          # acc += product

    add $8, %rax                # tmp pointer += 8
    lea (%rcx, %r8, 8), %rcx    # C pointer += nl*8

    inc %rdx
    cmp %r14, %rdx
    jne .Lk2

    # Store D[i][j] = acc
    mov %rdi, %rax
    imul %r8, %rax              # rax = i * nl
    add %rsi, %rax              # rax = i*nl + j
    lea (%r12, %rax, 8), %rax
    movsd %xmm2, (%rax)

    inc %rsi
    cmp %r8, %rsi
    jne .Lj2

    inc %rdi
    cmp %r13, %rdi
    jne .Li2

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
