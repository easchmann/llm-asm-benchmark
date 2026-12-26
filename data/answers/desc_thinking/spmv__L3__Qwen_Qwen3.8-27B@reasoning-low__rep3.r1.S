    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    40(%rsp), %r10        # y pointer (7th arg, at original rsp)
    xorl    %r11d, %r11d          # row = 0

.row_loop:
    cmpq    %r11, %rdi
    jge     .done

    # Load row boundaries
    movq    (%rdx, %r11, 8), %rbx     # start = rowptr[row]
    movq    8(%rdx, %r11, 8), %r12    # end   = rowptr[row+1]
    subq    %rbx, %r12                # nnz   = end - start

    # Setup pointers
    leaq    (%rcx, %rbx, 8), %r13     # &col[start]
    leaq    (%r8,  %rbx, 8), %r14     # &val[start]

    # Initialize accumulator
    vxorpd  %xmm0, %xmm0, %xmm0       # acc = 0.0

    # Inner loop over nonzeros in this row
    testq   %r12, %r12
    je      .store_y

.nnz_loop:
    movq    (%r13), %rax              # j = col[k]
    vmovsd  8(%r9, %rax), %xmm1       # xmm1 = x[j]
    vmulsd  (%r14), %xmm1, %xmm1      # xmm1 = x[j] * val[k]
    vaddsd  %xmm1, %xmm0, %xmm0       # acc += x[j] * val[k]
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    jnz     .nnz_loop

.store_y:
    vmovsd  %xmm0, 8(%r10, %r11)     # y[row] = acc
    incq    %r11
    jmp     .row_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size spmv, .-spmv
