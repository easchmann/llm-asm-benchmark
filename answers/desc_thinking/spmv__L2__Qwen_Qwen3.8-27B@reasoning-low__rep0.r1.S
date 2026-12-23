.text
.globl spmv

spmv:
    movq    rax, [rsp+8]            # y pointer (7th arg on stack)
    pushq   rbx
    pushq   r12
    pushq   r13
    pushq   r14
    pushq   r15

    # At this point:
    #   rdi = nrows
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   rax = y

    xorl    ebx, ebx                # i = 0

.row_loop:
    cmpq    rbx, rdi
    je      .done

    movq    r12, [rdx + rbx*8]     # start = rowptr[i]
    movq    r13, [rdx + rbx*8 + 8] # end   = rowptr[i+1]

    xorps   xmm0, xmm0             # acc = 0.0

    movq    r14, r12               # j = start
.inner_loop:
    cmpq    r14, r13
    je      .inner_done

    movq    r15, [rcx + r14*8]    # c  = col[j]
    movsd   xmm1, [r9 + r15*8]    # xv = x[c]
    movsd   xmm2, [r8 + r14*8]    # v  = val[j]
    mulsd   xmm1, xmm2             # xv * v
    addsd   xmm0, xmm1             # acc += xv * v

    incq    r14
    jmp     .inner_loop

.inner_done:
    movsd   [rax + rbx*8], xmm0   # y[i] = acc

    incq    rbx
    jmp     .row_loop

.done:
    popq    r15
    popq    r14
    popq    r13
    popq    r12
    popq    rbx
    ret
