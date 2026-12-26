    .globl gesummv
    .type gesummv, @function
    .text
    .p2align 4

gesummv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments (System V x86-64):
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

    mov %rdi, %r12          # r12 = n
    movapd %xmm0, %xmm6     # xmm6 = alpha
    movapd %xmm1, %xmm7     # xmm7 = beta
    mov %rsi, %rbx          # rbx = A
    mov %rdx, %r11          # r11 = B
    mov %rcx, %r15          # r15 = tmp
    mov %r8, %r14           # r14 = x
    mov %r9, %r13           # r13 = y

    # Precompute n/2 and n%2 for 2-wide processing
    mov %r12, %r10
    shr $1, %r10            # r10 = n/2
    mov %r12, %rax
    and $1, %rax
    mov %rax, %r9           # r9 = n%2

    # ================================================================
    # Phase 1: tmp[i] = dot(A[i,:], x)  for i = 0..n-1
    # ================================================================
    mov %rbx, %rsi          # rsi = pointer to row 0 of A
    mov %r12, %rcx          # rcx = n (row counter)

.Lp1_row:
    xorpd %xmm0, %xmm0      # acc = 0
    mov %r14, %rdx          # rdx = x
    mov %rsi, %r8           # r8 = A row pointer

    mov %r10, %rax
.Lp1_inner:
    movupd (%rdx), %xmm1
    movupd (%r8), %xmm2
    mulpd %xmm1, %xmm2
    addpd %xmm2, %xmm0
    add $16, %rdx
    add $16, %r8
    dec %rax
    jnz .Lp1_inner

    # Scalar tail (at most 1 element)
    mov %r9, %rax
    test %rax, %rax
    jz .Lp1_done
.Lp1_tail:
    movsd (%rdx), %xmm3
    movsd (%r8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0
    dec %rax
    jnz .Lp1_tail
.Lp1_done:

    # Horizontal sum: xmm0 = [a, b] -> a+b
    movhlps %xmm0, %xmm1    # xmm1 = [b, 0]
    addsd %xmm1, %xmm0      # xmm0 = [a+b, *]

    # Store to tmp[row_index]
    mov %r12, %rax
    sub %rcx, %rax            # rax = row index = n - rcx
    movsd %xmm0, (%r15,%rax,8)

    # Advance to next row
    lea (%rsi,%r12,8), %rsi
    dec %rcx
    jnz .Lp1_row

    # ================================================================
    # Phase 2: y[i] = alpha*tmp[i] + beta*dot(B[i,:], x)
    # ================================================================
    mov %r11, %rsi          # rsi = pointer to row 0 of B
    mov %r12, %rcx          # rcx = n

.Lp2_row:
    xorpd %xmm0, %xmm0      # acc = 0
    mov %r14, %rdx          # rdx = x
    mov %rsi, %r8           # r8 = B row pointer

    mov %r10, %rax
.Lp2_inner:
    movupd (%rdx), %xmm1
    movupd (%r8), %xmm2
    mulpd %xmm1, %xmm2
    addpd %xmm2, %xmm0
    add $16, %rdx
    add $16, %r8
    dec %rax
    jnz .Lp2_inner

    # Scalar tail (at most 1 element)
    mov %r9, %rax
    test %rax, %rax
    jz .Lp2_done
.Lp2_tail:
    movsd (%rdx), %xmm3
    movsd (%r8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0
    dec %rax
    jnz .Lp2_tail
.Lp2_done:

    # Horizontal sum
    movhlps %xmm0, %xmm1    # xmm1 = [b, 0]
    addsd %xmm1, %xmm0      # xmm0 = [a+b, *] = dot(B[i,:], x)

    # y[i] = alpha*tmp[i] + beta*dot
    mov %r12, %rax
    sub %rcx, %rax            # rax = row index
    movsd (%r15,%rax,8), %xmm1   # xmm1 = tmp[i]
    mulsd %xmm6, %xmm1         # xmm1 = alpha * tmp[i]
    mulsd %xmm7, %xmm0         # xmm0 = beta * dot
    addsd %xmm1, %xmm0         # xmm0 = beta*dot + alpha*tmp[i]

    movsd %xmm0, (%r13,%rax,8)  # y[i] = result

    # Advance to next row
    lea (%rsi,%r12,8), %rsi
    dec %rcx
    jnz .Lp2_row

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv
