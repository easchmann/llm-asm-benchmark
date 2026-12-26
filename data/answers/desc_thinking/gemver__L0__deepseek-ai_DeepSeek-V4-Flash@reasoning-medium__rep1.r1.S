    .text
    .globl gemver
gemver:
    # Prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Save alpha/beta (caller-saved XMMs)
    movsd %xmm8, -48(%rbp)
    movsd %xmm9, -56(%rbp)

    # Save arguments in callee-saved / dedicated registers
    mov %rdi, %rbx              # n
    movsd %xmm0, %xmm8          # alpha
    movsd %xmm1, %xmm9          # beta

    # System V register assignment:
    # rdi=n, xmm0=alpha, xmm1=beta,
    # rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2,
    # stack: 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z
    mov %rsi, %r12              # A
    mov %rdx, %r13              # u1
    mov %rcx, %r14              # v1
    mov %r8, %r15               # u2
    mov %r9, %r10               # v2
    mov 16(%rbp), %r11          # w
    mov 24(%rbp), %r9           # x
    mov 32(%rbp), %r8           # y
    mov 40(%rbp), %rdx          # z

    # ------------------------------------------------------------------
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor %esi, %esi              # i = 0
.L1_i:
    cmp %rbx, %rsi
    jge .L1_end

    # row pointer = A + i*n
    mov %rsi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdi

    movsd (%r13,%rsi,8), %xmm2  # u1[i]
    movsd (%r15,%rsi,8), %xmm3  # u2[i]

    xor %ecx, %ecx              # j = 0
.L1_j:
    cmp %rbx, %rcx
    jge .L1_j_end

    movsd (%rdi,%rcx,8), %xmm0      # A[i*n+j]
    movsd (%r14,%rcx,8), %xmm1      # v1[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    movsd (%r10,%rcx,8), %xmm1      # v2[j]
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0

    movsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    jmp .L1_j
.L1_j_end:
    inc %rsi
    jmp .L1_i
.L1_end:

    # ------------------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    xor %esi, %esi              # i = 0
.L2_i:
    cmp %rbx, %rsi
    jge .L2_end

    xorpd %xmm0, %xmm0          # sum = 0
    xor %ecx, %ecx              # j = 0
.L2_j:
    cmp %rbx, %rcx
    jge .L2_j_end

    # address = A + (j*n + i)*8
    mov %rcx, %rax
    imulq %rbx, %rax
    addq %rsi, %rax
    leaq (%r12,%rax,8), %rax

    movsd (%rax), %xmm1         # A[j*n+i]
    movsd (%r8,%rcx,8), %xmm2   # y[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rcx
    jmp .L2_j
.L2_j_end:
    mulsd %xmm9, %xmm0          # beta * sum
    movsd (%r9,%rsi,8), %xmm1   # x[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rsi,8)

    inc %rsi
    jmp .L2_i
.L2_end:

    # ------------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    xor %esi, %esi
.L3_i:
    cmp %rbx, %rsi
    jge .L3_end

    movsd (%r9,%rsi,8), %xmm0
    addsd (%rdx,%rsi,8), %xmm0
    movsd %xmm0, (%r9,%rsi,8)

    inc %rsi
    jmp .L3_i
.L3_end:

    # ------------------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    xor %esi, %esi              # i = 0
.L4_i:
    cmp %rbx, %rsi
    jge .L4_end

    # row pointer = A + i*n
    mov %rsi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdi

    xorpd %xmm0, %xmm0          # sum = 0
    xor %ecx, %ecx              # j = 0
.L4_j:
    cmp %rbx, %rcx
    jge .L4_j_end

    movsd (%rdi,%rcx,8), %xmm1  # A[i*n+j]
    movsd (%r9,%rcx,8), %xmm2   # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rcx
    jmp .L4_j
.L4_j_end:
    mulsd %xmm8, %xmm0          # alpha * sum
    movsd (%r11,%rsi,8), %xmm1  # w[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rsi,8)

    inc %rsi
    jmp .L4_i
.L4_end:

    # Epilogue
    movsd -48(%rbp), %xmm8
    movsd -56(%rbp), %xmm9
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
