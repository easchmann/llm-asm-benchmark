    .globl spmv
    .text
    .p2align 4

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V ABI:
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   (stack) y

spmv:
    # Save the stack frame
    push %rbp
    mov %rsp, %rbp

    # Push callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments
    # After prologue:
    #   [rbp+8]  = return address
    #   [rbp+16] = nrows (arg1) - but we have it in %rdi
    #   [rbp+24] = ncols (arg2) - %rsi
    #   [rbp+32] = rowptr (arg3) - %rdx
    #   [rbp+40] = col (arg4) - %rcx
    #   [rbp+48] = val (arg5) - %r8
    #   [rbp+56] = x (arg6) - %r9
    #   [rbp+64] = y (arg7) - on stack

    # Let's re-read the stack argument for y
    # With rbp setup:
    #   rbp+8  = return address
    #   rbp+16 = original arg1 (nrows)
    #   rbp+24 = original arg2 (ncols)
    #   rbp+32 = original arg3 (rowptr)
    #   rbp+40 = original arg4 (col)
    #   rbp+48 = original arg5 (val)
    #   rbp+56 = original arg6 (x)
    #   rbp+64 = original arg7 (y)

    mov %rdi, %r11       # r11 = nrows
    mov %rdx, %rbx       # rbx = rowptr
    mov %rcx, %r13       # r13 = col
    mov %r8, %r14        # r14 = val
    mov %r9, %r15        # r15 = x
    mov 64(%rbp), %r12   # r12 = y pointer

    # Zero out the output array first (y has nrows elements)
    # We'll compute each row and store, so we don't need to pre-zero,
    # but let's just accumulate properly in each row.

    xor %eax, %eax       # i = 0

.row_loop:
    cmp %r11, %rax
    jge .done

    # Get rowptr[i] and rowptr[i+1]
    lea (%rbx,%rax,8), %rcx   # address of rowptr[i]
    mov (%rcx), %rdx          # rdx = rowptr[i]  (start)
    mov 8(%rcx), %r8          # r8 = rowptr[i+1] (end)

    # Initialize accumulator for this row
    xorpd %xmm0, %xmm0

    # Loop over nonzeros in this row
    mov %rdx, %rdi            # k = start
.nnz_loop:
    cmp %r8, %rdi
    jge .row_done

    # Get col[k]
    mov (%r13,%rdi,8), %rsi   # col[k]
    # Get val[k]
    movsd (%r14,%rdi,8), %xmm1
    # Get x[col[k]]
    movsd (%r15,%rsi,8), %xmm2
    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rdi
    jmp .nnz_loop

.row_done:
    # Store y[i] = xmm0
    movsd %xmm0, (%r12,%rax,8)

    inc %rax
    jmp .row_loop

.done:
    # Restore
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
