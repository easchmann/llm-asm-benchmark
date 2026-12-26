.globl spmv
.type spmv, @function
spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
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
    # 7th argument (y) on stack at 8(%rsp) at function entry.
    # After 6 pushes (48 bytes), return address at 48(%rsp), y at 56(%rsp).

    movq    %rdi, %r10            # nrows -> loop counter (caller-saved)
    movq    %rdx, %r12            # rowptr
    movq    %rcx, %r13            # col
    movq    %r8,  %r14            # val
    movq    %r9,  %r15            # x
    movq    56(%rsp), %rbp        # y
    xorq    %rbx, %rbx            # row index i = 0

.Lrow_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12, %rbx, 8), %rax         # rowptr[i]
    movq    8(%r12, %rbx, 8), %rdx        # rowptr[i+1]
    subq    %rax, %rdx                    # len = rowptr[i+1] - rowptr[i]
    jz      .Lzero_row

    # Set up pointers for this row
    leaq    (%r13, %rax, 8), %rsi         # col_base = col + rowptr[i]*8
    leaq    (%r14, %rax, 8), %rdi         # val_base = val + rowptr[i]*8

    # Initialize accumulator
    xorpd   %xmm0, %xmm0                  # sum = 0.0

.Linner_loop:
    movq    (%rsi), %rax                  # load column index
    movsd   (%r15, %rax, 8), %xmm1        # load x[col]
    movsd   (%rdi), %xmm2                 # load val
    mulsd   %xmm2, %xmm1                  # x[col] * val
    addsd   %xmm1, %xmm0                  # accumulate
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .Linner_loop

    movsd   %xmm0, (%rbp, %rbx, 8)        # y[i] = sum
    jmp     .Lnext_row

.Lzero_row:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbp, %rbx, 8)        # y[i] = 0

.Lnext_row:
    incq    %rbx
    decq    %r10
    jnz     .Lrow_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size spmv, .-spmv
