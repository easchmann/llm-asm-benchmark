.globl spmv
.type spmv, @function
spmv:
    # Load y from stack (7th argument) before pushing callee-saved registers
    mov 8(%rsp), %r10          # y = 8(%rsp)

    # Save callee-saved register %rbx (used as temporary for col index)
    push %rbx

    # Register assignment:
    # %rdi = nrows (counter)
    # %rsi = row index i
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %r10 = y
    # %rax = start index (j)
    # %r11 = end index
    # %rbx = temporary for col[j] (callee-saved, saved above)

    xor %rsi, %rsi             # i = 0

.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx, %rsi, 8), %rax      # start = rowptr[i]
    mov 8(%rdx, %rsi, 8), %r11     # end = rowptr[i+1]

    xorpd %xmm0, %xmm0             # sum = 0.0

    cmp %rax, %r11
    je .Lstore_result              # empty row

.Linner_loop:
    # Load col[j] into %rbx
    mov (%rcx, %rax, 8), %rbx      # col[j]
    # Load val[j]
    movsd (%r8, %rax, 8), %xmm1    # val[j]
    # Load x[col[j]]
    movsd (%r9, %rbx, 8), %xmm2    # x[col[j]]
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rax                       # j++
    cmp %rax, %r11
    jne .Linner_loop

.Lstore_result:
    movsd %xmm0, (%r10, %rsi, 8)   # y[i] = sum

    inc %rsi                       # i++
    dec %rdi                       # nrows--
    jne .Louter_loop

    pop %rbx
    ret

.size spmv, .-spmv
