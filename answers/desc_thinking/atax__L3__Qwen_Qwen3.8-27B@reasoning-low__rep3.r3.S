    .globl atax
    .text
    .type atax, @function

atax:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %rbx      # rbx = A
    mov %rcx, %r14      # r14 = x
    mov %r8, %r15       # r15 = y
    mov %r9, %r11       # r11 = tmp

    # r10 = n * 8 (row stride in bytes)
    mov %r13, %r10
    shl $3, %r10

    # ===== Step 1: tmp = A * x =====
    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xor %rax, %rax          # rax = i = 0
    lea 0(%rbx), %rdx       # rdx = pointer to A[0]

.Lstep1:
    cmp %r12, %rax
    jge .Lstep1_done

    # Dot product of row i with x using SSE2 (2 doubles at a time)
    mov %r13, %rcx
    shr $1, %rcx            # rcx = n / 2 (number of double-wide groups)

    xorps %xmm0, %xmm0
    lea 0(%rdx), %rsi       # row pointer
    lea 0(%r14), %r9        # x pointer

.Ls1_main:
    test %rcx, %rcx
    jz .Ls1_rem
    movupd (%rsi), %xmm1
    movupd (%r9), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $16, %rsi
    addq $16, %r9
    decq %rcx
    jmp .Ls1_main

.Ls1_rem:
    # Handle remainder if n is odd
    test $1, %r13
    jz .Ls1_hsum
    movsd (%rsi), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

.Ls1_hsum:
    # Horizontal sum: xmm0 = [s0, s1] -> s0+s1
    unpckhpd %xmm0, %xmm1   # xmm1 = [s1, s1]
    addsd %xmm1, %xmm0      # xmm0 = [s0+s1, s1]

    movsd %xmm0, 0(%r11, %rax, 8)
    addq %r10, %rdx
    incq %rax
    jmp .Lstep1

.Lstep1_done:
    # ===== Step 2: y = A^T * tmp =====
    # y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]
    xor %rax, %rax          # rax = j = 0

.Lstep2:
    cmp %r13, %rax
    jge .Lstep2_done

    xorps %xmm0, %xmm0
    lea 0(%rbx, %rax, 8), %rdx   # rdx = &A[j]
    lea 0(%r11), %rsi            # rsi = &tmp[0]
    mov %r12, %rcx               # rcx = m

.Ls2_inner:
    test %rcx, %rcx
    jz .Ls2_store
    decq %rcx
    movsd (%rdx), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq %r10, %rdx
    addq $8, %rsi
    jmp .Ls2_inner

.Ls2_store:
    movsd %xmm0, 0(%r15, %rax, 8)
    incq %rax
    jmp .Lstep2

.Lstep2_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size atax, .-atax
