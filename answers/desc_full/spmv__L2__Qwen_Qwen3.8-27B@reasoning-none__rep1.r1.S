    .text
    .globl spmv
    .type spmv, @function

spmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # nrows
    # rsi = ncols, not needed
    mov %rdx, %r14        # rowptr
    mov %rcx, %r13        # col
    # r8 = val, r9 = x
    mov %rdi, %rdi        # keep rdi? no, we need y from the stack
    # y is the 7th argument, on the stack at rbp+8 (after pushing rbp)
    # Let's recalculate: at entry, rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, [rsp+8]=y
    # After push %rbp, rsp has decreased by 8, so y is now at rsp+8
    # After mov %rsp, %rbp, rbp points to the saved rbp
    # So y is at rbp+8? No.
    # Let me re-trace:
    # Entry: [rsp]=y (8th arg), [rsp+8]=? Actually no.
    # System V: 1st arg rdi, 2nd rsi, 3rd rdx, 4th rcx, 5th r8, 6th r9, 7th [rsp], 8th [rsp+8]
    # So y is at [rsp] on entry.
    # After push %rbp: [rsp]=old_rbp, [rsp+8]=y
    # After mov %rsp, %rbp: rbp = rsp, so y is at [rbp+8]

    mov 8(%rbp), %rbx     # r15 = y

    mov $0, %r11          # i = 0

.row_loop:
    cmp %r12, %r11
    jge .done

    lea (%r14, %r11, 8), %rax
    mov (%rax), %r10      # r10 = rowptr[i] = start
    lea 8(%rax), %rax
    mov (%rax), %rax      # rax = rowptr[i+1] = end

    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx, %r11, 8)

.nnz_loop:
    cmp %rax, %r10
    jge .next_row

    mov (%r13, %r10, 8), %r15   # r15 = col[j]
    movsd (%r8, %r10, 8), %xmm1   # xmm1 = val[j]
    movsd (%r9, %r15, 8), %xmm2   # xmm2 = x[col_idx]
    mulsd %xmm2, %xmm1
    addsd (%rbx, %r11, 8), %xmm1
    movsd %xmm1, (%rbx, %r11, 8)
    inc %r10
    jmp .nnz_loop

.next_row:
    inc %r11
    jmp .row_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spmv, .-spmv
