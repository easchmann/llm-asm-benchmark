# spmv: y[i] = sum_k val[k] * x[col[k]] over CSR row i
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      y on stack (7th argument)

    .text
    .globl spmv
    .type spmv, @function
spmv:
    push    %rbx                    # callee-saved; used for k_end
    push    %r12                    # callee-saved; used for col index

    # After two pushes, the 7th argument (y) is at 8 (return address) + 16 = 24(%rsp)
    mov     24(%rsp), %r10          # r10 = y

    xor     %r11, %r11              # r11 = i = 0
    test    %rdi, %rdi
    jle     .Ldone                  # nrows <= 0: nothing to do

.Lrow:
    mov     (%rdx,%r11,8), %rax     # k     = rowptr[i]
    mov     8(%rdx,%r11,8), %rbx    # kend  = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # sum   = 0.0
    cmp     %rbx, %rax              # empty row?
    jge     .Lstore

.Lnz:
    mov     (%rcx,%rax,8), %r12     # c = col[k]
    movsd   (%r8,%rax,8), %xmm1     # v = val[k]
    mulsd   (%r9,%r12,8), %xmm1     # v *= x[c]
    addsd   %xmm1, %xmm0            # sum += v
    inc     %rax
    cmp     %rbx, %rax
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
    inc     %r11
    cmp     %rdi, %r11
    jl      .Lrow

.Ldone:
    pop     %r12
    pop     %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
