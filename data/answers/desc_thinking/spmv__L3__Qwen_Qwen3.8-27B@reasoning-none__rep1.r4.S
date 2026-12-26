    .text
    .globl spmv
    .type spmv, @function

    # void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
    #           const double *val, const double *x, double *y)
    #
    # System V x86-64 calling convention:
    #   %rdi = nrows
    #   %rsi = ncols
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   stack = y (7th argument)

    .p2align 4
spmv:
    # Save callee-saved registers
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Arguments:
    #   %rdi = nrows
    #   %rsi = ncols (not used directly)
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   [rsp+8] at entry = y (but we've pushed registers, so it's at a different offset)

    # Let's retrieve y from the stack. At function entry before any pushes:
    #   [rsp+0] = return address
    #   [rsp+8] = y
    #
    # After push %rbp: [rsp+0]=rbp, [rsp+8]=ret, [rsp+16]=y
    # After mov %rsp,%rbp: rbp points to saved rbp
    # After push %rbx: [rbp+16] = y
    # After push %r12: [rbp+24] = y
    # After push %r13: [rbp+32] = y
    # After push %r14: [rbp+40] = y
    # After push %r15: [rbp+48] = y
    #
    # So y is at [rbp+48]

    mov    48(%rbp), %r12      # r12 = y

    mov    %rdi, %r13          # r13 = nrows
    mov    %rdx, %r14          # r14 = rowptr
    mov    %rcx, %r15          # r15 = col
    mov    %r8, %rbx           # rbx = val
    mov    %r9, %rdx           # rdx = x

    # Outer loop: i from 0 to nrows-1
    xor    %rax, %rax          # rax = i = 0

.Lspmv_outer:
    cmp    %r13, %rax
    jge    .Lspmv_done

    # Compute rowptr[i] and rowptr[i+1]
    # rowptr[i] is at r14 + rax*8
    lea    (%r14, %rax, 8), %rcx
    mov    (%rcx), %rcx            # rcx = rowptr[i] (start index k)
    
    # rowptr[i+1] is at r14 + (rax+1)*8
    lea    1(%rax), %r11
    mov    (%r14, %r11, 8), %r8   # r8 = rowptr[i+1] (end index)

    # Accumulator for this row
    xorpd  %xmm0, %xmm0           # xmm0 = 0.0

    # Inner loop: k from rcx to r8-1
    mov    %rcx, %rdi             # rdi = k (current index)

.Lspmv_inner:
    cmp    %r8, %rdi
    jge    .Lspmv_next_row

    # col[k]
    lea    (%r15, %rdi, 8), %r11  # r11 = &col[k]
    mov    (%r11), %r11           # r11 = col[k] (column index)

    # x[col[k]]
    movsd  (%rdx, %r11, 8), %xmm1 # xmm1 = x[col[k]]

    # val[k]
    lea    (%rbx, %rdi, 8), %r10  # r10 = &val[k]
    movsd  (%r10), %xmm2          # xmm2 = val[k]

    # xmm0 += xmm1 * xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rdi
    jmp    .Lspmv_inner

.Lspmv_next_row:
    # Store y[i] = xmm0
    lea    (%r12, %rax, 8), %r11  # r11 = &y[i]
    movsd  %xmm0, (%r11)

    inc    %rax
    jmp    .Lspmv_outer

.Lspmv_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size spmv, .-spmv
