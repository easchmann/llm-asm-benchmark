    .code64
    .text
    .globl spmv
    .type spmv, @function

spmv:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi              # r12 = nrows
    mov r13, rdx              # r13 = rowptr
    mov r14, rcx              # r14 = col
    mov r15, r8               # r15 = val
    mov r10, r9               # r10 = x
    mov r11, [rsp+48]         # r11 = y (7th argument)

    xor rax, rax              # i = 0

    cmp rax, r12
    jge .Ldone

.Lrow_loop:
    mov rsi, [r13 + rax*8]       # rsi = rowptr[i]   (start)
    mov rdx, [r13 + rax*8 + 8]   # rdx = rowptr[i+1] (end)

    xorps xmm0, xmm0             # acc = 0.0

    cmp rsi, rdx
    jge .Lstore_y

.Linner_loop:
    mov rbx, [r14 + rsi*8]       # rbx = col[j]
    movsd xmm1, [r15 + rsi*8]    # xmm1 = val[j]
    movsd xmm2, [r10 + rbx*8]    # xmm2 = x[col[j]]
    mulsd xmm1, xmm2              # xmm1 = val[j] * x[col[j]]
    addsd xmm0, xmm1              # acc += val[j] * x[col[j]]
    inc rsi
    cmp rsi, rdx
    jl .Linner_loop

.Lstore_y:
    movsd [r11 + rax*8], xmm0     # y[i] = acc
    inc rax
    cmp rax, r12
    jl .Lrow_loop

.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size spmv, .-spmv
