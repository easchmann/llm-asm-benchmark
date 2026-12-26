.text
.globl spmv

spmv:
    movq    8(%rsp), %rax           # y pointer (7th arg on stack)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # At this point:
    #   %rdi = nrows
    #   %rsi = ncols
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   %rax = y

    xorl    %ebx, %ebx              # i = 0

.row_loop:
    cmpq    %rbx, %rdi
    je      .done

    movq    (%rdx, %rbx, 8), %r12   # start = rowptr[i]
    movq    8(%rdx, %rbx, 8), %r13  # end   = rowptr[i+1]

    xorps   %xmm0, %xmm0            # acc = 0.0

    movq    %r12, %r14              # j = start
.inner_loop:
    cmpq    %r14, %r13
    je      .inner_done

    movq    (%rcx, %r14, 8), %r15   # c  = col[j]
    movsd   (%r9, %r15, 8), %xmm1   # xv = x[c]
    movsd   (%r8, %r14, 8), %xmm2   # v  = val[j]
    mulsd   %xmm2, %xmm1             # xv * v
    addsd   %xmm1, %xmm0             # acc += xv * v

    incq    %r14
    jmp     .inner_loop

.inner_done:
    movsd   %xmm0, (%rax, %rbx, 8)  # y[i] = acc

    incq    %rbx
    jmp     .row_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
