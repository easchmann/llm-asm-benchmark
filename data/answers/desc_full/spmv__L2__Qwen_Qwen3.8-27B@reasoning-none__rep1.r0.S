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
    mov [rbp + 16], %rbx  # y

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
