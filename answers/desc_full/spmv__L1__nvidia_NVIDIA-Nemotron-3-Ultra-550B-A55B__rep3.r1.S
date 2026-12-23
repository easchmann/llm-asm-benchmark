.globl spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # RDI = nrows
    # RSI = ncols (unused)
    # RDX = rowptr
    # RCX = col
    # R8  = val
    # R9  = x
    # [RSP+56] = y (7th argument, after 6 pushes + return address)

    movq    %rdi, %r12          # r12 = nrows
    movq    %rdx, %r13          # r13 = rowptr
    movq    %rcx, %r14          # r14 = col
    movq    %r8,  %r15          # r15 = val
    movq    %r9,  %rbx          # rbx = x
    movq    56(%rsp), %rbp      # rbp = y

    xorq    %rax, %rax          # row index i = 0
    testq   %r12, %r12
    jle     .Louter_done        # nrows >= 1 per spec, but safe

.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%rax,8), %rsi         # rsi = rowptr[i] (start)
    movq    8(%r13,%rax,8), %rdi        # rdi = rowptr[i+1] (end)
    subq    %rsi, %rdi                  # rdi = nnz in this row

    # Zero accumulator
    vxorpd  %xmm0, %xmm0, %xmm0         # xmm0 = 0.0

    testq   %rdi, %rdi
    je      .Lstore_result              # empty row -> store 0.0

    # Inner loop over nonzeros
    movq    %rsi, %r10          # r10 = current index k
    cmpq    $2, %rdi
    jl      .Linner_scalar      # nnz == 1

.Linner_vector:
    # Process two nonzeros
    vmovsd  (%r15,%r10,8), %xmm1        # val[k]
    vmovsd  8(%r15,%r10,8), %xmm2       # val[k+1]
    movq    (%r14,%r10,8), %r11         # col[k]
    movq    8(%r14,%r10,8), %r8         # col[k+1]
    vmovsd  (%rbx,%r11,8), %xmm3        # x[col[k]]
    vmovsd  (%rbx,%r8,8), %xmm4         # x[col[k+1]]
    vmulsd  %xmm3, %xmm1, %xmm1         # val[k] * x[col[k]]
    vmulsd  %xmm4, %xmm2, %xmm2         # val[k+1] * x[col[k+1]]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $2, %r10
    subq    $2, %rdi
    cmpq    $2, %rdi
    jge     .Linner_vector

    testq   %rdi, %rdi
    je      .Lstore_result

.Linner_scalar:
    # Process one nonzero
    vmovsd  (%r15,%r10,8), %xmm1        # val[k]
    movq    (%r14,%r10,8), %r11         # col[k]
    vmovsd  (%rbx,%r11,8), %xmm2        # x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lstore_result:
    vmovsd  %xmm0, (%rbp,%rax,8)        # y[i] = sum

    incq    %rax
    cmpq    %r12, %rax
    jne     .Louter_loop

.Louter_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
