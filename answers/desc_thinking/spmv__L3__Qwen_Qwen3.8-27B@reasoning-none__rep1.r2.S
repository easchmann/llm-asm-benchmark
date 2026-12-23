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
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # At function entry (after push rbp; mov rsp,rbp):
    #   [rbp+0]  = saved rbp
    #   [rbp+8]  = return address
    #   [rbp+16] = y (7th argument)
    #
    # After pushing rbx, r12, r13, r14, r15:
    #   [rbp+16] is still y

    mov    16(%rbp), %r12      # r12 = y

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
    lea    (%r14, %rax, 8), %rcx   # rcx = &rowptr[i]
    mov    (%rcx), %rcx            # rcx = rowptr[i] = start
    mov    8(%rcx - %r14, 8), %r8  # r8 = rowptr[i+1] = end
    # Wait, that's wrong. Let me fix:
    # &rowptr[i] = r14 + rax*8
    # rowptr[i] = *(r14 + rax*8)
    # rowptr[i+1] = *(r14 + (rax+1)*8)

    lea    (%r14, %rax, 8), %rcx   # rcx = &rowptr[i]
    mov    (%rcx), %rcx            # rcx = rowptr[i] (start index k)
    mov    8(%r14, %rax, 8), %r8   # r8 = rowptr[i+1] (end index)

    # Accumulator for this row
    xorpd  %xmm0, %xmm0           # xmm0 = 0.0

    # Inner loop: k from rcx to r8-1
    mov    %rcx, %rdx             # rdx = k (current index)

.Lspmv_inner:
    cmp    %r8, %rdx
    jge    .Lspmv_next_row

    # col[k]
    lea    (%r15, %rdx, 8), %r11  # r11 = &col[k]
    mov    (%r11), %r11           # r11 = col[k] (column index)

    # x[col[k]]
    movsd  (%rdx, %r11, 8), %xmm1 # xmm1 = x[col[k]]

    # val[k]
    lea    (%rbx, %rdx, 8), %r10  # r10 = &val[k]
    movsd  (%r10), %xmm2          # xmm2 = val[k]

    # xmm0 += xmm1 * xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rdx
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
