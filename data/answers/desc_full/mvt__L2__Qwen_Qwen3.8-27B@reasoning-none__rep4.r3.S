    .text
    .globl mvt
    .p2align 4

mvt:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Save callee-saved registers we'll use
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up pointers
    mov %rsi, %r12      # r12 = x1
    mov %rdx, %r13      # r13 = x2
    mov %rcx, %r14      # r14 = y_1
    mov %r8,  %r15      # r15 = y_2
    mov %r9,  %rbp      # rbp = A
    mov %rdi, %rax      # rax = n

    test %rax, %rax
    je .done

    # ============================================================
    # Compute x1 = x1 + A * y_1
    # For each i in [0, n):
    #   x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]
    # ============================================================

    xor %rcx, %rcx       # i = 0
.x1_outer:
    cmp %rax, %rcx
    je .x1_done

    # i = rcx
    # A_row = A + i*n
    mov %rax, %rdx
    imul %rcx, %rdx      # rdx = i * n
    lea (%rbp, %rdx, 8), %rdx   # rdx = &A[i*n]  (A_row)

    # Load x1[i]
    movsd (%r12, %rcx, 8), %xmm0   # xmm0 = x1[i]

    # Accumulate dot product
    xor %rdi, %rdi       # j = 0
    xorpd %xmm1, %xmm1   # xmm1 = 0.0 (accumulator)
.x1_inner:
    cmp %rax, %rdi
    je .x1_inner_done

    # Load A[i*n + j]
    movsd (%rdx, %rdi, 8), %xmm2   # xmm2 = A[i*n + j]
    # Load y_1[j]
    movsd (%r14, %rdi, 8), %xmm3   # xmm3 = y_1[j]
    # xmm1 += xmm2 * xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rdi
    jmp .x1_inner
.x1_inner_done:
    # xmm1 has the dot product
    # x1[i] += xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r12, %rcx, 8)

    inc %rcx
    jmp .x1_outer
.x1_done:

    # ============================================================
    # Compute x2 = x2 + A^T * y_2
    # For each j in [0, n):
    #   x2[j] += sum_{i=0}^{n-1} A[i*n+j] * y_2[i]
    # ============================================================

    xor %rcx, %rcx       # j = 0
.x2_outer:
    cmp %rax, %rcx
    je .x2_done

    # j = rcx
    # Load x2[j]
    movsd (%r13, %rcx, 8), %xmm0   # xmm0 = x2[j]

    # Accumulate dot product: sum_{i=0}^{n-1} A[i*n+j] * y_2[i]
    xor %rdi, %rdi       # i = 0
    xorpd %xmm1, %xmm1   # xmm1 = 0.0
    mov %rcx, %r11       # r11 = j * 8 (offset for j in bytes)

.x2_inner:
    cmp %rax, %rdi
    je .x2_inner_done

    # A[i*n + j] is at A + (i*n + j)*8
    # Compute offset = (i*n + j) * 8
    # = i*n*8 + j*8
    mov %rax, %rdx
    imul %rdi, %rdx      # rdx = i * n
    lea (%rdx, %rdx, 7), %rdx   # rdx = (i*n) * 8
    add %r11, %rdx       # rdx = (i*n + j) * 8
    movsd (%rbp, %rdx), %xmm2      # xmm2 = A[i*n + j]
    movsd (%r15, %rdi, 8), %xmm3   # xmm3 = y_2[i]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rdi
    jmp .x2_inner
.x2_inner_done:
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %rcx, 8)

    inc %rcx
    jmp .x2_outer
.x2_done:

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .size mvt, .-mvt
