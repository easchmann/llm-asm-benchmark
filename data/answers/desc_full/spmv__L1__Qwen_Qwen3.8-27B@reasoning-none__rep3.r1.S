    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V AMD64:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # (%rsp) = y (7th argument, passed on stack)

    # We need to save the stack frame pointer and set up our frame
    # First, save the old rbp
    pushq %rbp
    movq %rsp, %rbp

    # Now the arguments:
    # rdi = nrows
    # rsi = ncols (not used in computation but we preserve it)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rbp+8] = y (since we pushed rbp, y is at [rbp+8])

    # Save callee-saved registers we plan to use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # Load y from [rbp+8]
    movq 8(%rbp), %r15      # r15 = y

    # Load arguments into callee-saved registers
    movq %rdi, %r13         # r13 = nrows
    movq %rdx, %r14         # r14 = rowptr
    movq %rcx, %r12         # r12 = col
    movq %r8, %r11          # r11 = val
    movq %r9, %r10          # r10 = x

    # i = 0
    movq $0, %rax

.Louter_loop:
    # start = rowptr[i], end = rowptr[i+1]
    leaq (%r14,%rax,8), %rsi    # rsi = &rowptr[i]
    movq (%rsi), %rbx           # rbx = start = rowptr[i]
    movq 8(%rsi), %rcx          # rcx = end = rowptr[i+1]

    # Accumulator = 0.0
    xorpd %xmm0, %xmm0

    # Inner loop: k from start to end-1
    movq %rbx, %rdx

.Linner_loop:
    cmpq %rdx, %rcx
    jge .Linner_done

    # idx = col[rdx]
    movq (%r12,%rdx,8), %rsi    # rsi = col[k]

    # v = val[rdx]
    movsd (%r11,%rdx,8), %xmm1  # xmm1 = val[k]

    # xval = x[col[k]]
    movsd (%r10,%rsi,8), %xmm2  # xmm2 = x[col[k]]

    # acc += v * xval
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .Linner_loop

.Linner_done:
    # y[i] = acc
    movsd %xmm0, (%r15,%rax,8)

    incq %rax
    cmpq %rax, %r13
    jl .Louter_loop

    # Epilogue: restore saved registers
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spmv, .-spmv
