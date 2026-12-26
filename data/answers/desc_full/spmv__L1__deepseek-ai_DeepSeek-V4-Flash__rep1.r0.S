    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   (stack) = y

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                 # keep stack aligned

    mov     16(%rbp), %r10           # y pointer (after pushes: rbp+16)
    xor     %r11, %r11               # i = 0

.Lrow_loop:
    cmp     %rdi, %r11
    jae     .Ldone

    mov     (%rdx, %r11, 8), %r12    # rowptr[i]
    lea     1(%r11), %r13
    mov     (%rdx, %r13, 8), %r13    # rowptr[i+1]

    xor     %r14, %r14               # sum accumulator (double in xmm0)
    vxorpd  %xmm0, %xmm0, %xmm0

    cmp     %r12, %r13
    je      .Lempty_row

.Lcol_loop:
    mov     (%rcx, %r12, 8), %rax    # col[k]
    movsd   (%r8, %r12, 8), %xmm1    # val[k]
    mulsd   (%r9, %rax, 8), %xmm1    # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0
    inc     %r12
    cmp     %r12, %r13
    jne     .Lcol_loop

.Lempty_row:
    movsd   %xmm0, (%r10, %r11, 8)   # y[i] = sum
    inc     %r11
    jmp     .Lrow_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size spmv, .-spmv
