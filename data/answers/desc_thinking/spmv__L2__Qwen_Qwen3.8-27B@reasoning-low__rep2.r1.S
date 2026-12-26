    .code64
    .globl spmv
    .text
    .type spmv, @function
    .size spmv, .-spmv

spmv:
    # System V AMD64 ABI:
    # rdi     = nrows
    # rsi     = ncols
    # rdx     = rowptr
    # rcx     = col
    # r8      = val
    # r9      = x
    # [rsp+8] = y

    mov     r10, [rsp+8]           # r10 = y

    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r11

    mov     rbx, rdi               # rbx = nrows
    mov     r12, rdx               # r12 = rowptr
    mov     r13, rcx               # r13 = col
    mov     r14, r8                # r14 = val
    mov     r15, r9                # r15 = x

    xor     r11d, r11d             # i = 0

.row_loop:
    cmp     r11, rbx
    jge     .done

    # Load row boundaries
    mov     rax, [r12 + r11*8]     # rax = rowptr[i]
    mov     rcx, [r12 + r11*8 + 8] # rcx = rowptr[i+1]

    xorps   xmm0, xmm0             # sum = 0.0

    # Skip inner loop if row is empty
    cmp     rax, rcx
    je      .store_y

    mov     rsi, rax               # j = rowptr[i]

.inner_loop:
    cmp     rsi, rcx
    jge     .store_y
    mov     rdx, [r13 + rsi*8]    # rdx = col[j]
    movsd   xmm1, [r15 + rdx*8]   # xmm1 = x[col[j]]
    mulsd   xmm1, [r14 + rsi*8]   # xmm1 = val[j] * x[col[j]]
    addsd   xmm0, xmm1            # sum += val[j] * x[col[j]]
    inc     rsi
    jmp     .inner_loop

.store_y:
    movsd   [r10 + r11*8], xmm0   # y[i] = sum

    inc     r11
    jmp     .row_loop

.done:
    pop     r11
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .section .note.GNU-stack,"",@progbits
