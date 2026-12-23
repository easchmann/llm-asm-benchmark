.code64
.text
.globl spmv
.type spmv, @function

spmv:
    mov 8(%rsp), %r11          # r11 = y (7th arg, before any pushes)
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12             # r12 = nrows
    mov %rdx, %r13             # r13 = rowptr
    mov %rcx, %r14             # r14 = col
    mov %r8, %r15              # r15 = val
    mov %r9, %rbx              # rbx = x

    xor %rax, %rax             # i = 0
    test %r12, %r12
    jle .Ldone

.Lrow_loop:
    mov (%r13, %rax, 8), %rsi       # rsi = rowptr[i]
    mov 8(%r13, %rax, 8), %rdx      # rdx = rowptr[i+1]
    xorps %xmm0, %xmm0              # acc = 0.0

.Linner_loop:
    cmp %rsi, %rdx
    jge .Lstore_y
    mov (%r14, %rsi, 8), %r10       # r10 = col[rsi]
    movsd (%r15, %rsi, 8), %xmm1    # xmm1 = val[rsi]
    movsd (%rbx, %r10, 8), %xmm2    # xmm2 = x[col[rsi]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .Linner_loop

.Lstore_y:
    movsd %xmm0, (%r11, %rax, 8)
    inc %rax
    cmp %rax, %r12
    jl .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spmv, .-spmv
