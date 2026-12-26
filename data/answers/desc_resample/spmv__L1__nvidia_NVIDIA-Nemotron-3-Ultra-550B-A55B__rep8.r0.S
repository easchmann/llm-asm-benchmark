.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Arguments (System V AMD64 ABI):
     *   rdi = nrows
     *   rsi = ncols
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   [rsp+8] = y   (7th argument on stack)
     */
    mov     8(%rsp), %r11          # load y pointer (before pushing rbx)
    push    %rbx                   # save callee-saved register for temporary use
    xor     %r10, %r10             # i = 0 (row index)

.Louter:
    cmp     %r10, %rdi             # compare i with nrows
    jge     .Lend                  # if i >= nrows, exit

    xorpd   %xmm0, %xmm0           # accumulator = 0.0
    mov     (%rdx,%r10,8), %rax    # start = rowptr[i]
    mov     8(%rdx,%r10,8), %rsi   # end   = rowptr[i+1] (overwrite ncols)
    cmp     %rax, %rsi
    jge     .Lstore                # empty row if start >= end

.Linner:
    mov     (%rcx,%rax,8), %rbx    # col[k]
    movsd   (%r8,%rax,8), %xmm1    # val[k]
    movsd   (%r9,%rbx,8), %xmm2    # x[col[k]]
    mulsd   %xmm2, %xmm1           # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           # accumulate
    inc     %rax                   # k++
    cmp     %rax, %rsi
    jl      .Linner                # loop while k < end

.Lstore:
    movsd   %xmm0, (%r11,%r10,8)   # y[i] = accumulator
    inc     %r10                   # i++
    jmp     .Louter

.Lend:
    pop     %rbx                   # restore rbx
    ret

.size spmv, .-spmv
