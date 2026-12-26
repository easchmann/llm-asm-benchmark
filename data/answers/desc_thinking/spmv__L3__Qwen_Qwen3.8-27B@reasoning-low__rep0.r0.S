.text
.globl spmv
.type spmv, @function

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Load y (7th argument, on the stack)
    movq    16(%rbp), %r12      # r12 = y
    movq    %rdi, %r14          # r14 = nrows (outer loop counter)
    movq    %r12, %r13          # r13 = pointer to current y[i]
    # rdx = rowptr, rcx = col, r8 = val, r9 = x (from arguments)

.Louter:
    movq    (%rdx), %rax        # rax = rowptr[i] = start
    movq    8(%rdx), %rbx       # rbx = rowptr[i+1] = end
    movq    %rax, %r10          # r10 = j (current nonzero index)
    xorps   %xmm0, %xmm0        # accumulator = 0.0

.Linner:
    cmpq    %rbx, %r10
    jge     .Linner_done

    movq    (%rcx,%r10,8), %rax   # rax = col[j]
    movsd   (%r8,%r10,8), %xmm1   # xmm1 = val[j]
    movsd   (%r9,%rax,8), %xmm2   # xmm2 = x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .Linner

.Linner_done:
    movsd   %xmm0, (%r13)         # y[i] = accumulator
    addq    $16, %rdx             # rowptr += 2 (advance to next row)
    addq    $8, %r13              # y pointer += 1 (next output element)
    decq    %r14
    jnz     .Louter

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
