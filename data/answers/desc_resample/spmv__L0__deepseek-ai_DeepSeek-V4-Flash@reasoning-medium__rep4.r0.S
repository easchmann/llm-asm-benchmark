.section .text
.globl spmv
spmv:
    # Load pointer to y from stack (7th argument)
    mov 8(%rsp), %r10

    # Preserve callee-saved registers we use
    push %rbx
    push %rbp

    # i = 0
    mov $0, %r11

    # If nrows <= 0, skip the loop
    cmp $0, %rdi
    jle .Lend

.Louter:
    # k = rowptr[i]
    mov (%rdx,%r11,8), %rsi
    # end = rowptr[i+1]
    mov 8(%rdx,%r11,8), %rbp

    # sum = 0.0
    xorps %xmm0, %xmm0

.Linner:
    # if k >= end, exit inner loop
    cmp %rbp, %rsi
    jge .Lstore

    # Load col[k] into rbx
    mov (%rcx,%rsi,8), %rbx

    # Load val[k]
    movsd (%r8,%rsi,8), %xmm1
    # Multiply by x[col[k]]
    mulsd (%r9,%rbx,8), %xmm1
    # Add to sum
    addsd %xmm1, %xmm0

    # k++
    inc %rsi
    jmp .Linner

.Lstore:
    # y[i] = sum
    movsd %xmm0, (%r10,%r11,8)

    # i++
    inc %r11
    cmp %rdi, %r11
    jl .Louter

.Lend:
    # Restore callee-saved registers
    pop %rbp
    pop %rbx
    ret
