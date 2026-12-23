.section .text
.globl spmv
.type spmv, @function
spmv:
.cfi_startproc
    # Arguments:
    #   RDI = nrows
    #   RSI = ncols (unused)
    #   RDX = rowptr
    #   RCX = col
    #   R8  = val
    #   R9  = x
    #   stack: 8(%rsp) = y

    mov     8(%rsp), %r10          # y pointer
    mov     %rdi, %r11             # row counter = nrows
    mov     %rdx, %rax             # rowptr iterator
    test    %r11, %r11
    jz      .Ldone

.Lrow_loop:
    mov     (%rax), %rdi           # start = rowptr[i]
    mov     8(%rax), %rsi          # end   = rowptr[i+1]
    add     $8, %rax               # advance rowptr iterator
    xorpd   %xmm0, %xmm0           # sum = 0.0
    cmp     %rdi, %rsi
    jle     .Lstore_sum            # empty row

.Linner_loop:
    mov     (%rcx, %rdi, 8), %rdx  # col[k]
    movsd   (%r8, %rdi, 8), %xmm1  # val[k]
    mulsd   (%r9, %rdx, 8), %xmm1  # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           # accumulate
    inc     %rdi
    cmp     %rsi, %rdi
    jl      .Linner_loop

.Lstore_sum:
    movsd   %xmm0, (%r10)          # y[i] = sum
    add     $8, %r10               # advance y pointer
    dec     %r11
    jnz     .Lrow_loop

.Ldone:
    ret
.cfi_endproc
.size spmv, .-spmv
