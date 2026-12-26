    .text
    .globl spmv
    .align 16
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   stack arg 1 (= 56(%rsp) after six pushes) = y
#
# Register allocation:
#   %rdi : rows remaining (loop counter)
#   %rbx : col base pointer (callee-saved)
#   %rbp : val base pointer (callee-saved)
#   %r12 : x base pointer (callee-saved)
#   %r13 : y write pointer, advances by 8 per row (callee-saved)
#   %r15 : rowptr read pointer, advances by 8 per row (callee-saved)
#   %rax : scratch index k (nonzero index within row)
#   %r10 : scratch (not needed later)
#   %r11 : end index of current row
#   %rsi : scratch (column index)
#   %xmm0 : row accumulator
#   %xmm1 : product scratch
spmv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     56(%rsp), %r13          # y (first stack argument at rsp+8+6*8)
    mov     %rdx, %r15              # rowptr
    mov     %rcx, %rbx              # col
    mov     %r8,  %rbp              # val
    mov     %r9,  %r12              # x

    test    %rdi, %rdi
    jz      .Ldone

.Lrow_loop:
    # start of row i: rowptr[i]; end: rowptr[i+1]
    mov     (%r15), %rax            # k = rowptr[i]
    mov     8(%r15), %r11           # end = rowptr[i+1]
    add     $8, %r15                # advance rowptr pointer for next row

    pxor    %xmm0, %xmm0            # sum = 0.0 (handles empty rows)

.Linner_loop:
    cmp     %r11, %rax
    jae     .Linner_end
    mov     (%rbx,%rax,8), %rsi     # c = col[k]
    movsd   (%rbp,%rax,8), %xmm1    # v = val[k]
    mulsd   (%r12,%rsi,8), %xmm1    # v *= x[c]
    addsd   %xmm1, %xmm0            # sum += v
    inc     %rax
    jmp     .Linner_loop

.Linner_end:
    movsd   %xmm0, (%r13)           # y[i] = sum
    add     $8, %r13                # advance y pointer
    dec     %rdi
    jnz     .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   spmv, .-spmv
    .type   spmv, @function
