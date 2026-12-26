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
    subq  $8, %rsp               # align stack

    movq  %rdi, %r12             # r12 = nrows
    movq  %rsi, %r13             # r13 = ncols
    movq  %rdx, %r14             # r14 = rowptr
    movq  %rcx, %r15             # r15 = col
    movq  %r8, %rbx              # rbx = val
    movq  %r9, %rcx              # rcx = x   (reuse rcx)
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

    # We'll unroll by 4 elements when possible
    movq  %r11, %rax             # k = start
    movq  %r8, %rdx              # end
    subq  %r11, %rdx             # count = end - start
    movq  %rdx, %rcx
    shrq  $2, %rcx               # number of 4-element chunks
    jz    .Lscalar_loop

    # Process 4 elements at a time using AVX2
.Lvec_loop:
    # Load 4 column indices (longs)
    vmovupd (%r15,%rax,8), %ymm1   # but we need them as integers for gather? We'll just scalar-load 4 columns and 4 vals, then compute.
    # Since gather is not used (to keep compatibility), we'll just do scalar loads inside the vector loop for simplicity.
    # This is a simple approach: do 4 scalar multiplies and add to accumulator.
    vmovsd  0(%rbx,%rax,8), %xmm2
    vmovsd  8(%rbx,%rax,8), %xmm3
    vmovsd  16(%rbx,%rax,8), %xmm4
    vmovsd  24(%rbx,%rax,8), %xmm5
    # load x values
    movq    (%r15,%rax,8), %rsi
    movsd   (%rcx,%rsi,8), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm0
    movq    8(%r15,%rax,8), %rsi
    movsd   (%rcx,%rsi,8), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm0
    movq    16(%r15,%rax,8), %rsi
    movsd   (%rcx,%rsi,8), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm0
    movq    24(%r15,%rax,8), %rsi
    movsd   (%rcx,%rsi,8), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm0

    addq    $4, %rax
    decq    %rcx
    jnz     .Lvec_loop

.Lscalar_tail:
    movq    %r8, %rdx
    subq    %rax, %rdx           # remaining elements (0..3)
    jz      .Lstore

.Lscalar_loop:
    movq    (%r15,%rax,8), %rsi   # col index
    movsd   (%rbx,%rax,8), %xmm1  # val
    movsd   (%rcx,%rsi,8), %xmm2  # x[col]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    decq    %rdx
    jnz     .Lscalar_loop

.Lstore:
    movsd   %xmm0, (%r9,%r10,8)   # y[i] = sum
    jmp     .Linc

.Lrow_empty:
    movsd   %xmm0, (%r9,%r10,8)   # y[i] = 0

.Linc:
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
