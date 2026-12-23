    .section .text
    .globl spmv
    .type spmv, @function

spmv:
    # Parameters (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr (long*)
    # %rcx = col (long*)
    # %r8  = val (double*)
    # %r9  = x (double*)
    # stack[+8] = y (double*)

    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp

    # Save arguments to local variables
    # We need 7 qwords of stack space
    movq    %rdi, -8(%rbp)      # nrows
    movq    %rdx, -16(%rbp)     # rowptr
    movq    %rcx, -24(%rbp)     # col
    movq    %r8,  -32(%rbp)     # val
    movq    %r9,  -40(%rbp)     # x
    movq    8(%rbp), -48(%rbp)  # y (7th arg, at offset 8 from old rsp)

    # Load working registers
    movq    -8(%rbp),  %r10     # r10 = nrows
    movq    -16(%rbp), %r11     # r11 = rowptr
    movq    -24(%rbp), %r12     # r12 = col
    movq    -32(%rbp), %r13     # r13 = val
    movq    -40(%rbp), %r14     # r14 = x
    movq    -48(%rbp), %r15     # r15 = y

    # Check if nrows > 0
    testq   %r10, %r10
    jle     .Ldone

    xorl    %eax, %eax           # i = 0

.Louter_loop:
    # Compute rowptr[i] and rowptr[i+1]
    leaq    0(%r11,%rax,8), %rcx   # &rowptr[i]
    movq    (%rcx), %rbx           # start = rowptr[i]
    movq    8(%rcx), %r8           # end = rowptr[i+1]

    # y[i] = 0.0
    leaq    0(%r15,%rax,8), %rdx   # &y[i]
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # If start == end, skip inner loop
    cmpq    %r8, %rbx
    je      .Lnext_row

    movq    %rbx, %r9              # k = start

.Linner_loop:
    # Load col[k]
    leaq    0(%r12,%r9,8), %rcx    # &col[k]
    movq    (%rcx), %rcx           # col[k]

    # Load val[k]
    leaq    0(%r13,%r9,8), %rdx    # &val[k]
    movsd   (%rdx), %xmm1          # val[k]

    # Load x[col[k]]
    movsd   0(%r14,%rcx,8), %xmm2  # x[col[k]]

    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r9
    cmpq    %r8, %r9
    jl      .Linner_loop

    # Store y[i]
    leaq    0(%r15,%rax,8), %rdx
    movsd   %xmm0, (%rdx)

.Lnext_row:
    incq    %rax
    cmpq    %r10, %rax
    jl      .Louter_loop

.Ldone:
    leave
    ret

    .size spmv, .-spmv
