    .globl spmv
    .text
    .p2align 4
spmv:
    # System V ABI:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # [rsp+8*8] = y

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r11      # nrows
    mov %rsi, %r12      # ncols
    mov %rdx, %rbx      # rowptr
    mov %rcx, %r13      # col
    mov %r8, %r14       # val
    mov %r9, %r15       # x
    mov %rsp, %rax
    add $8, %rax
    mov (%rax), %r10    # y pointer

    # We'll loop over rows
    xor %eax, %eax      # i = 0
.row_loop:
    cmp %r11, %rax
    jge .done

    # Get rowptr[i] and rowptr[i+1]
    lea (%rbx,%rax,8), %r11  # address of rowptr[i]
    mov (%r11), %rcx         # rowptr[i]
    mov 8(%r11), %r8         # rowptr[i+1]

    # y[i] = 0.0
    xorpd %xmm0, %xmm0

    # Loop over nonzeros in this row
    # k goes from rcx to r8-1
    mov %rcx, %r11            # k
.nnz_loop:
    cmp %r8, %r11
    jge .row_done

    # Get col[k]
    mov (%r13,%r11,8), %r12   # col[k]
    # Get val[k]
    movsd (%r14,%r11,8), %xmm1
    # Get x[col[k]]
    movsd (%r15,%r12,8), %xmm2
    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r11
    jmp .nnz_loop

.row_done:
    # Store y[i] = xmm0
    movsd %xmm0, (%r10,%rax,8)

    inc %rax
    jmp .row_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
