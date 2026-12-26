.section .text
.global spmv
.type spmv, @function

spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # y is at 8(%rsp) after pushing rbp (System V ABI: 7th arg on stack)
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r11          # y (8(%rbp) is saved rbp, 16(%rbp) is 7th arg)
    movq    %rdi, %r12              # nrows
    movq    %rdx, %r13              # rowptr
    movq    %rcx, %r14              # col
    movq    %r8,  %r15              # val
    movq    %r9,  %rbx              # x

    xorq    %rax, %rax              # row index i = 0
    testq   %r12, %r12
    jle     .Lexit

.Louter_loop:
    movq    (%r13,%rax,8), %r8      # rowptr[i]
    movq    8(%r13,%rax,8), %r9     # rowptr[i+1]
    cmpq    %r8, %r9
    je      .Lempty_row

    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

.Linner_loop:
    cmpq    %r8, %r9
    jle     .Lstore_result

    vmovsd  (%r15,%r8,8), %xmm1     # val[k]
    movq    (%r14,%r8,8), %rcx      # col[k]
    vmovsd  (%rbx,%rcx,8), %xmm2    # x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1     # val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += ...
    incq    %r8
    jmp     .Linner_loop

.Lstore_result:
    vmovsd  %xmm0, (%r11,%rax,8)    # y[i] = sum
    jmp     .Lnext_row

.Lempty_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)

.Lnext_row:
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter_loop

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
