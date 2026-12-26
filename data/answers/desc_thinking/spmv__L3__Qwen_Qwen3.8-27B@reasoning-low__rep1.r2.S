.code64
.text
.globl spmv
.type spmv, @function

spmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12            # r12 = nrows
    mov %rdx, %r13            # r13 = rowptr
    mov %rcx, %r14            # r14 = col
    mov %r8, %r15             # r15 = val
    mov %r9, %r10             # r10 = x
    mov 48(%rsp), %r11        # r11 = y (7th argument)

    xor %rax, %rax            # i = 0

    cmp %rax, %r12
    jge .Ldone

.Lrow_loop:
    mov (%r13, %rax, 8), %rsi      # rsi = rowptr[i]   (start)
    mov 8(%r13, %rax, 8), %rdx     # rdx = rowptr[i+1] (end)

    xorps %xmm0, %xmm0             # acc = 0.0

    cmp %rsi, %rdx
    jge .Lstore_y

.Linner_loop:
    mov (%r14, %rsi, 8), %rbx      # rbx = col[j]
    movsd (%r15, %rsi, 8), %xmm1   # xmm1 = val[j]
    movsd (%r10, %rbx, 8), %xmm2   # xmm2 = x[col[j]]
    mulsd %xmm2, %xmm1              # xmm1 = val[j] * x[col[j]]
    addsd %xmm1, %xmm0              # acc += val[j] * x[col[j]]
    inc %rsi
    cmp %rsi, %rdx
    jl .Linner_loop

.Lstore_y:
    movsd %xmm0, (%r11, %rax, 8)   # y[i] = acc
    inc %rax
    cmp %rax, %r12
    jl .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size spmv, .-spmv
