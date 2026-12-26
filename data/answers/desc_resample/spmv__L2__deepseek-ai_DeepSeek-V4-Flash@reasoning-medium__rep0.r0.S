.text
.globl spmv
.type spmv, @function

spmv:
    # Prologue: save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12        # nrows
    movq %rdx, %r13        # rowptr
    movq %rcx, %r14        # col
    movq %r8, %r15         # val
    movq %r9, %rbx         # x
    movq 56(%rsp), %rbp    # y (after 6 pushes: ret addr + 6*8)

    # i = 0 (use RSI as row index)
    xorq %rsi, %rsi

.Lrow_loop:
    cmp %r12, %rsi
    jge .Ldone

    # start = rowptr[i]
    movq (%r13, %rsi, 8), %rax
    # end = rowptr[i+1]
    movq 8(%r13, %rsi, 8), %rdx

    # if start == end, y[i] = 0.0 and continue
    cmp %rax, %rdx
    je .Lzero

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # j = start (use RCX)
    movq %rax, %rcx

.Linner_loop:
    cmp %rdx, %rcx
    jge .Lstore_sum

    # load val[j]
    movsd (%r15, %rcx, 8), %xmm1
    # load col[j] (index is 64-bit long)
    movq (%r14, %rcx, 8), %rax
    # load x[col[j]]
    movsd (%rbx, %rax, 8), %xmm2
    # sum += val[j] * x[col[j]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .Linner_loop

.Lstore_sum:
    # y[i] = sum
    movsd %xmm0, (%rbp, %rsi, 8)
    jmp .Lrow_next

.Lzero:
    # y[i] = 0.0 (store 64-bit zero)
    movq $0, %rax
    movq %rax, (%rbp, %rsi, 8)

.Lrow_next:
    incq %rsi
    jmp .Lrow_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spmv, .-spmv
