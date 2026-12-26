.text
.globl spmv

spmv:
    mov     rax, [rsp+8]            # y pointer (7th arg on stack)
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # At this point:
    #   rdi = nrows
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   rax = y

    xor     ebx, ebx                # i = 0

.row_loop:
    cmp     rbx, rdi
    je      .done

    mov     r12, [rdx + rbx*8]     # start = rowptr[i]
    mov     r13, [rdx + rbx*8 + 8] # end   = rowptr[i+1]

    xorps   xmm0, xmm0             # acc = 0.0

    mov     r14, r12               # j = start
.inner_loop:
    cmp     r14, r13
    je      .inner_done

    mov     r15, [rcx + r14*8]    # c  = col[j]
    movsd   xmm1, [r9 + r15*8]    # xv = x[c]
    movsd   xmm2, [r8 + r14*8]    # v  = val[j]
    mulsd   xmm1, xmm2             # xv * v
    addsd   xmm0, xmm1             # acc += xv * v

    inc     r14
    jmp     .inner_loop

.inner_done:
    movsd   [rax + rbx*8], xmm0   # y[i] = acc

    inc     rbx
    jmp     .row_loop

.done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
