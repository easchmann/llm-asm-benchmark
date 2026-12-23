# spmv: y = A*x for a CSR matrix, x86-64 System V, GNU as (AT&T syntax)
#
# Arguments:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     stack[8] (at entry) = y
#
# Register use:
#   rsi = i (row), rax = k (nonzero index), rbx = row end,
#   r11 = column index, r10 = y, xmm0 = accumulator, xmm1 = temp

        .text
        .globl  spmv
        .type   spmv, @function

spmv:
        push    %rbx                    # rbx is callee-saved
        mov     16(%rsp), %r10          # y (return address + pushed rbx shift the offset by 8)
        xor     %esi, %esi              # i = 0

.Lrow_loop:
        cmp     %rdi, %rsi              # if i >= nrows, done
        jge     .Ldone

        mov     (%rdx,%rsi,8), %rax     # k   = rowptr[i]
        mov     8(%rdx,%rsi,8), %rbx    # end = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # sum = 0.0

.Linner:
        cmp     %rbx, %rax              # while k < end
        jge     .Lstore
        mov     (%rcx,%rax,8), %r11     # j = col[k]
        movsd   (%r8,%rax,8), %xmm1     # v = val[k]
        mulsd   (%r9,%r11,8), %xmm1     # v * x[j]
        addsd   %xmm1, %xmm0            # sum += v * x[j]
        inc     %rax
        jmp     .Linner

.Lstore:
        movsd   %xmm0, (%r10,%rsi,8)    # y[i] = sum (empty rows give 0.0)
        inc     %rsi
        jmp     .Lrow_loop

.Ldone:
        pop     %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
