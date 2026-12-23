.code64
.text
.globl spmv
.type spmv, @function

spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    movq    %r9,  %r12        # r12 = x
    movq    %rdx, %r13        # r13 = rowptr
    movq    %rcx, %r14        # r14 = col
    movq    %r8,  %r15        # r15 = val
    movq    56(%rsp), %r11   # r11 = y (7th arg on stack)

    testq   %rdi, %rdi
    je      .Ldone

.Lrow_loop:
    movq    (%r13),    %rax   # rax = rowptr[i] = start
    movq    8(%r13),   %rcx   # rcx = rowptr[i+1] = end
    addq    $16, %r13         # r13 += 2 * sizeof(long)

    subq    %rax, %rcx        # rcx = nnz

    leaq    (%r14, %rax, 8), %rbx   # rbx = &col[start]
    leaq    (%r15, %rax, 8), %rsi   # rsi = &val[start]

    xorps   %xmm0, %xmm0      # accumulator = 0.0

    testq   %rcx, %rcx
    je      .Lstore_result

.Linner_loop:
    movq    (%rbx), %rax              # rax = column index
    movsd   (%r12, %rax, 8), %xmm1    # xmm1 = x[col]
    mulsd   (%rsi), %xmm1             # xmm1 *= val
    addsd   %xmm1, %xmm0              # accumulate
    addq    $8, %rbx
    addq    $8, %rsi
    decq    %rcx
    jnz     .Linner_loop

.Lstore_result:
    movsd   %xmm0, (%r11)     # y[i] = accumulator
    addq    $8, %r11

    decq    %rdi
    jnz     .Lrow_loop

.Ldone:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
