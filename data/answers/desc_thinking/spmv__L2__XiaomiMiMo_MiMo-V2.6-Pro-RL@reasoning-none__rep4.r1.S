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

    # EABI arguments
    # rdi = nrows
    # rsi = ncols
    # rcx = rowptr
    # r8  = col
    # r9  = val
    # 16(%rbp) = x
    # 24(%rbp) = y

    movq    16(%rbp), %r11      # r11 = x (pointer)
    movq    24(%rbp), %r12      # r12 = y (pointer)

    # Rowptr limit
    leaq    8(%rcx, %rdi, 8), %rdx   # rdx = rowptr + 8*(nrows+1)

.L_row_loop:
    cmpq    %rdx, %rcx
    je      .L_return

    # Row bounds
    movq    (%rcx), %r13        # r13 = start_idx
    movq    8(%rcx), %r14       # r14 = end_idx

    # Initialize sum to 0.0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Check if we have elements
    cmpq    %r14, %r13
    jge     .L_store_result

    # Prepare 2x loop
    movq    %r14, %r15
    subq    %r13, %r15
    andq    $-2, %r15
    addq    %r13, %r15          # r15 = end for vector loop

    cmpq    %r15, %r13
    jge     .L_loop_tail_check

.L_vector_loop:
    movq    (%r8, %r13, 8), %rax
    movq    8(%r8, %r13, 8), %rbx
    shlq    $3, %rax
    shlq    $3, %rbx

    vmovsd  (%r9, %r13, 8), %xmm2
    vmovsd  8(%r9, %r13, 8), %xmm3

    vmovsd  (%r11, %rax), %xmm4
    vmovsd  (%r11, %rbx), %xmm5
    
    vfmadd231sd %xmm2, %xmm4, %xmm0
    vfmadd231sd %xmm3, %xmm5, %xmm0

    addq    $2, %r13
    cmpq    %r15, %r13
    jl      .L_vector_loop

.L_loop_tail_check:
    cmpq    %r14, %r13
    jge     .L_store_result

.L_tail_loop:
    movq    (%r8, %r13, 8), %rax
    shlq    $3, %rax
    vmovsd  (%r9, %r13, 8), %xmm2
    vmovsd  (%r11, %rax), %xmm4
    vfmadd231sd %xmm2, %xmm4, %xmm0
    
    incq    %r13
    cmpq    %r14, %r13
    jl      .L_tail_loop

.L_store_result:
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    addq    $8, %rcx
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
