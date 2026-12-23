.globl trmv
.type trmv, @function
trmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx        # rbx = n
    mov %rsi, %r12       # r12 = L
    mov %rdx, %r13       # r13 = x
    mov %rcx, %r14       # r14 = y

    xor %r15, %r15       # r15 = i (row index)
    xor %rax, %rax       # rax = byte offset of current row in L

.L_outer:
    # For row i, compute dot product of L[i][0..i] and x[0..i]
    lea 1(%r15), %rcx          # rcx = i + 1 (number of elements)
    lea (%r12, %rax), %r8     # r8 = &L[i][0]
    mov %r13, %r9              # r9 = &x[0]

    xorps %xmm0, %xmm0         # accumulator = 0

.L_dot:
    movsd (%r8), %xmm1
    mulsd (%r9), %xmm1
    addsd %xmm1, %xmm0
    add $8, %r8
    add $8, %r9
    dec %rcx
    jnz .L_dot

    # Store result
    movsd %xmm0, (%r14)
    add $8, %r14

    # Advance to next row: byte offset += n * 8
    lea (%rax, %rbx, 8), %rax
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
