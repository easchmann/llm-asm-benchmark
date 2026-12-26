.text
.globl mm2
mm2:
    # System V AMD64 ABI:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # xmm0=alpha, xmm1=beta
    # [rsp+8]=B, [rsp+16]=C, [rsp+24]=D

    # Load stack args into callee-saved regs BEFORE modifying rsp
    mov 8(%rsp), %r10        # r10 = B
    mov 16(%rsp), %r11       # r11 = C
    mov 24(%rsp), %rax       # rax = D (temp)

    # Set up frame and save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save all arguments to persistent registers
    mov %rdi, %r12           # r12 = ni
    mov %rsi, %r13           # r13 = nj
    mov %rdx, %r14           # r14 = nk
    mov %rcx, %r15           # r15 = nl
    mov %r8, %rbx            # rbx = tmp
    mov %rax, %rdi           # rdi = D
    # r9 = A
    # r10 = B
    # r11 = C
    # xmm0 = alpha
    # xmm1 = beta

    # ===== Phase 1: tmp = alpha * A * B =====
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk row-major, B is nk x nj row-major
    # Loop vars: rcx=i, rsi=j, rax=k
    # Pointers: rdx=&A[i][k], r8=&B[k][j]

    xor %rcx, %rcx           # i = 0
.Li1:
    # rdx = &A[i][0] = A + i*nk
    mov %rcx, %rax
    imul %r14, %rax          # rax = i * nk
    lea (%r9, %rax, 8), %rdx

    xor %rsi, %rsi           # j = 0
.Lj1:
    xorpd %xmm2, %xmm2       # acc = 0.0

    # r8 = &B[0][j] = B + j
    lea (%r10, %rsi, 8), %r8

    # k loop
    xor %rax, %rax           # k = 0
.Lk1:
    movsd (%rdx), %xmm3      # xmm3 = A[i][k]
    mulsd %xmm0, %xmm3       # xmm3 = alpha * A[i][k]
    mulsd (%r8), %xmm3       # xmm3 = (alpha*A[i][k]) * B[k][j]
    addsd %xmm3, %xmm2       # acc += product

    add $8, %rdx             # advance to A[i][k+1]
    lea (%r8, %r13, 8), %r8  # advance to B[k+1][j], stride = nj*8

    inc %rax
    cmp %r14, %rax
    jne .Lk1

    # Store tmp[i*nj + j] = acc
    mov %rcx, %rax
    imul %r13, %rax          # rax = i * nj
    add %rsi, %rax           # rax = i*nj + j
    lea (%rbx, %rax, 8), %rax
    movsd %xmm2, (%rax)

    inc %rsi
    cmp %r13, %rsi
    jne .Lj1

    inc %rcx
    cmp %r12, %rcx
    jne .Li1

    # ===== Phase 2: D = beta * D + tmp * C =====
    # D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    # tmp is ni x nj row-major, C is nj x nl row-major, D is ni x nl row-major
    # Loop vars: rcx=i, rsi=j, rax=k
    # Pointers: rdx=&tmp[i][k], r8=&C[k][j]

    xor %rcx, %rcx           # i = 0
.Li2:
    xor %rsi, %rsi           # j = 0
.Lj2:
    # Compute &D[i][j] = D + i*nl + j
    mov %rcx, %rax
    imul %r15, %rax          # rax = i * nl
    add %rsi, %rax           # rax = i*nl + j
    lea (%rdi, %rax, 8), %rax

    # acc = beta * D[i][j]
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2

    # rdx = &tmp[i][0] = tmp + i*nj
    mov %rcx, %rdx
    imul %r13, %rdx          # rdx = i * nj
    lea (%rbx, %rdx, 8), %rdx

    # r8 = &C[0][j] = C + j
    lea (%r11, %rsi, 8), %r8

    # k loop
    xor %rax, %rax           # k = 0
.Lk2:
    movsd (%rdx), %xmm3      # xmm3 = tmp[i][k]
    mulsd (%r8), %xmm3       # xmm3 = tmp[i][k] * C[k][j]
    addsd %xmm3, %xmm2       # acc += product

    add $8, %rdx             # advance to tmp[i][k+1]
    lea (%r8, %r15, 8), %r8  # advance to C[k+1][j], stride = nl*8

    inc %rax
    cmp %r13, %rax
    jne .Lk2

    # Store D[i][j] = acc
    # Recompute &D[i][j] since rax was clobbered by k loop
    mov %rcx, %rax
    imul %r15, %rax          # rax = i * nl
    add %rsi, %rax           # rax = i*nl + j
    lea (%rdi, %rax, 8), %rax
    movsd %xmm2, (%rax)

    inc %rsi
    cmp %r15, %rsi
    jne .Lj2

    inc %rcx
    cmp %r12, %rcx
    jne .Li2

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
