    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V AMD64 ABI arguments
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 16(%rbp) = y

    movq    16(%rbp), %r12      # r12 = y (pointer)

    # Rowptr limit: rowptr + 8*(nrows+1) = address of rowptr[nrows] (last read = rowptr[nrows])
    leaq    8(%rdx, %rdi, 8), %r11   # r11 = one past the last row's rowptr entry + 1... 
    # Actually we need rowptr[nrows] read as well: entries rowptr[0..nrows] => nrows+1 entries.
    # Loop condition: pointer < rowptr + 8*(nrows+1)
    # We'll iterate pointer p from rowptr to rowptr + 8*nrows inclusive for the "start" of each row.
    # Use r11 = rowptr + 8*nrows as the last valid start pointer (inclusive).
    leaq    (%rdx, %rdi, 8), %r11   # r11 = &rowptr[nrows]

.L_row_loop:
    cmpq    %r11, %rdx
    ja      .L_return

    # Row bounds
    movq    (%rdx), %r13        # r13 = start_idx
    movq    8(%rdx), %r14       # r14 = end_idx

    # sum = 0.0
    vpxor   %xmm0, %xmm0, %xmm0

    cmpq    %r14, %r13
    jge     .L_store_result

.L_loop:
    movq    (%rcx, %r13, 8), %rax
    shlq    $3, %rax
    vmovsd  (%r8, %r13, 8), %xmm2
    vmovsd  (%r9, %rax), %xmm4
    vfmadd231sd %xmm2, %xmm4, %xmm0
    
    incq    %r13
    cmpq    %r14, %r13
    jl      .L_loop

.L_store_result:
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    addq    $8, %rdx
    jmp     .L_row_loop

.L_return:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
