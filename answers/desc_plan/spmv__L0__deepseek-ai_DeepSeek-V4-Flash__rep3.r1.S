    .text
    .globl spmv

# void spmv(long nrows, long ncols, const long *rowptr,
#           const long *col, const double *val,
#           const double *x, double *y)
# System V calling convention:
#   rdi = nrows
#   rsi = ncols (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   is on the stack at 16(%rsp) before any pushes

spmv:
    # Save callee-saved registers we use
    push    %rbx
    push    %r12
    push    %r13

    # Load y pointer from stack
    # After 3 pushes, the stack has moved down by 24 bytes,
    # so y is now at 16+24 = 40(%rsp)
    mov     40(%rsp), %r12          # r12 = y

    # Keep rowptr in r13 for easier access
    mov     %rdx, %r13              # r13 = rowptr

    # Initialize row index i = 0
    xor     %ebx, %ebx              # rbx = i

outer_loop:
    cmp     %rdi, %rbx              # i < nrows ?
    jge     done

    # Load rowptr[i] into r10, rowptr[i+1] into r11
    mov     (%r13,%rbx,8), %r10     # r10 = rowptr[i]
    lea     1(%rbx), %rax           # rax = i+1
    mov     (%r13,%rax,8), %r11     # r11 = rowptr[i+1]

    # Zero the accumulator for this row
    vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0

    # If row is empty (rowptr[i] >= rowptr[i+1]) skip to store
    cmp     %r11, %r10
    jge     store_result

inner_loop:
    # Process one nonzero element at a time (scalar)
    # val[k] -> xmm1
    movsd   (%r8,%r10,8), %xmm1

    # col[k] -> rax
    mov     (%rcx,%r10,8), %rax

    # x[col[k]] -> xmm2
    movsd   (%r9,%rax,8), %xmm2

    # s += val[k] * x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # k++
    inc     %r10
    cmp     %r11, %r10
    jl      inner_loop

store_result:
    # y[i] = s
    movsd   %xmm0, (%r12,%rbx,8)

    # i++
    inc     %rbx
    jmp     outer_loop

done:
    # Restore callee-saved registers and return
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
