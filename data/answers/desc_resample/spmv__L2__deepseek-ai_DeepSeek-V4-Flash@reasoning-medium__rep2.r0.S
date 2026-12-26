    .text
    .globl spmv
spmv:
    # Save callee-saved registers (6 pushes maintain 16-byte alignment)
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy pointer arguments to callee-saved registers
    movq %rdx, %r12         # r12 = rowptr
    movq %rcx, %r13         # r13 = col
    movq %r8, %r14          # r14 = val
    movq %r9, %r15          # r15 = x
    movq 56(%rsp), %rbx     # rbx = y (after 6 pushes, offset = 8+6*8 = 56)

    movq %rdi, %rsi         # rsi = nrows (preserve loop bound)
    xorl %edi, %edi         # rdi = 0 (row index i)

.Lloop:
    cmpq %rsi, %rdi
    jge .Lend

    # Load start and end indices for current row
    movq (%r12,%rdi,8), %rax       # rax = rowptr[i]
    movq 8(%r12,%rdi,8), %r11      # r11 = rowptr[i+1]

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # j = start
    movq %rax, %rcx
    cmpq %r11, %rcx
    jge .Lrow_done

.Ljloop:
    # Load col[j] and val[j]
    movq (%r13,%rcx,8), %rdx       # rdx = col[j]
    movsd (%r14,%rcx,8), %xmm1     # xmm1 = val[j]
    movsd (%r15,%rdx,8), %xmm2     # xmm2 = x[col[j]]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rcx
    cmpq %r11, %rcx
    jl .Ljloop

.Lrow_done:
    movsd %xmm0, (%rbx,%rdi,8)     # y[i] = sum
    incq %rdi
    jmp .Lloop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
