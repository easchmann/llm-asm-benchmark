    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %rsi      # rsi = nrows (loop bound)
    movq    %rdx, %r12      # r12 = rowptr
    movq    %rcx, %r13      # r13 = col
    movq    %r8, %r14       # r14 = val
    movq    %r9, %r15       # r15 = x
    movq    16(%rbp), %rbx  # rbx = y

    xorl    %edi, %edi      # i = 0

.Louter:
    cmpq    %rsi, %rdi      # if i >= nrows
    jge     .Ldone

    # start = rowptr[i], end = rowptr[i+1]
    movq    (%r12,%rdi,8), %r9     # r9 = start
    leaq    1(%rdi), %rax          # rax = i+1
    movq    (%r12,%rax,8), %r8     # r8 = end

    xorpd   %xmm0, %xmm0           # sum = 0.0
    cmpq    %r9, %r8               # if start >= end (empty row)
    jle     .Lrowdone

.Linner:
    movq    (%r13,%r9,8), %rcx     # rcx = col[k]
    movsd   (%r15,%rcx,8), %xmm1   # xmm1 = x[col[k]]
    mulsd   (%r14,%r9,8), %xmm1    # xmm1 *= val[k]
    addsd   %xmm1, %xmm0           # sum += xmm1
    incq    %r9                    # k++
    cmpq    %r8, %r9               # k < end ?
    jl      .Linner

.Lrowdone:
    movsd   %xmm0, (%rbx,%rdi,8)   # y[i] = sum
    incq    %rdi                   # i++
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
