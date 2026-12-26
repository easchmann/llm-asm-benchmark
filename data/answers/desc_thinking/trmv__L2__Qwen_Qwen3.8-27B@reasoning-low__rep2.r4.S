.globl trmv
.type trmv, @function
trmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx        # rbx = n
    mov %rsi, %r12       # r12 = L (base pointer)
    mov %rdx, %r13       # r13 = x
    mov %rcx, %r14       # r14 = y

    xor %r15, %r15       # r15 = i (row index)

.L_outer:
    # Compute &L[i][0] = L + i*n*8
    mov %r15, %rax       # rax = i
    imul %rbx            # rdx:rax = i * n
    lea (%r12, %rax, 8), %r8   # r8 = L + (i*n)*8

    mov %r13, %r9         # r9 = &x[0]
    mov %r15, %rcx        # rcx = i
    inc %rcx              # rcx = i + 1 (number of elements in lower triangle of row i)

    xorpd %xmm0, %xmm0    # accumulator = 0.0

.L_dot:
    movsd (%r8), %xmm1
    mulsd (%r9), %xmm1
    addsd %xmm1, %xmm0
    add $8, %r8
    add $8, %r9
    dec %rcx
    jnz .L_dot

    movsd %xmm0, (%r14)   # y[i] = accumulator
    add $8, %r14          # advance y pointer

    inc %r15
    cmp %r15, %rbx
    jb .L_outer

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size trmv, .-trmv
