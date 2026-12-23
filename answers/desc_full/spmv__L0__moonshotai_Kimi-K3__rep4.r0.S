    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    // Arguments:
    //   rdi = nrows
    //   rdx = rowptr
    //   rcx = col
    //   r8  = val
    //   r9  = x
    //   8(%rsp) = y

    movq    8(%rsp), %rsi          // y
    xorl    %r11d, %r11d           // i = 0

.Lrow_loop:
    cmpq    %rdi, %r11
    jge     .Lreturn

    xorpd   %xmm0, %xmm0           // s = 0.0
    movq    (%rdx,%r11,8), %rax    // k = rowptr[i]

.Linner_loop:
    cmpq    8(%rdx,%r11,8), %rax
    jge     .Lstore

    movq    (%rcx,%rax,8), %r10    // j = col[k]
    movsd   (%r8,%rax,8), %xmm1    // val[k]
    mulsd   (%r9,%r10,8), %xmm1    // val[k] * x[j]
    addsd   %xmm1, %xmm0           // s += product

    incq    %rax
    jmp     .Linner_loop

.Lstore:
    movsd   %xmm0, (%rsi,%r11,8)   // y[i] = s
    incq    %r11
    jmp     .Lrow_loop

.Lreturn:
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
