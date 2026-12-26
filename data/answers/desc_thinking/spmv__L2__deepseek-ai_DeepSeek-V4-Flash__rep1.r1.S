    .text
    .globl spmv
spmv:
    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, stack: y

    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12             # r12 = nrows
    movq  %rsi, %r13             # r13 = ncols (unused)
    movq  %rdx, %r14             # r14 = rowptr
    movq  %rcx, %r15             # r15 = col
    movq  %r8, %rbx              # rbx = val
    movq  %r9, %rcx              # rcx = x  (keep x pointer in a callee-saved reg)
    movq  16(%rbp), %r9          # r9 = y

    xorl  %r10d, %r10d           # i = 0
.Lrow_loop:
    cmpq  %r12, %r10
    jge   .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq  (%r14,%r10,8), %r11    # start = rowptr[i]
    movq  8(%r14,%r10,8), %r8    # end = rowptr[i+1]

    xorpd %xmm0, %xmm0           # sum = 0.0

    cmpq  %r8, %r11
    jge   .Lrow_empty            # if start >= end, row is empty

    # Scalar loop for all elements in the row
    movq  %r11, %rax             # k = start
.Lscalar_loop:
    movq    (%r15,%rax,8), %rsi   # col index
    movsd   (%rbx,%rax,8), %xmm1  # val
    movsd   (%rcx,%rsi,8), %xmm2  # x[col]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lscalar_loop

.Lstore:
    movsd   %xmm0, (%r9,%r10,8)   # y[i] = sum
    jmp     .Linc

.Lrow_empty:
    movsd   %xmm0, (%r9,%r10,8)   # y[i] = 0

.Linc:
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
