    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Arguments (System V AMD64):
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   16(%rbp) = y

    movq    16(%rbp), %r12          # r12 = y

    xorl    %r13d, %r13d            # r13 = row index i

.L_row:
    cmpq    %rdi, %r13
    jge     .L_done

    movq    (%rdx, %r13, 8), %r10   # r10 = start = rowptr[i]
    movq    8(%rdx, %r13, 8), %r11  # r11 = end   = rowptr[i+1]

    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

    cmpq    %r11, %r10
    jge     .L_store

.L_inner:
    vmovsd  (%r8, %r10, 8), %xmm1   # xmm1 = val[e]
    movq    (%rcx, %r10, 8), %rax   # rax  = col[e]
    vmovsd  (%r9, %rax, 8), %xmm2   # xmm2 = x[col[e]]
    vmulsd  %xmm2, %xmm1, %xmm3     # xmm3 = val[e] * x[col[e]]
    vaddsd  %xmm3, %xmm0, %xmm0     # sum += that

    incq    %r10
    cmpq    %r11, %r10
    jl      .L_inner

.L_store:
    vmovsd  %xmm0, (%r12)           # y[i] = sum
    addq    $8, %r12
    incq    %r13
    jmp     .L_row

.L_done:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
