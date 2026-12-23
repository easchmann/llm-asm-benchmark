.section .text
.globl spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers and align stack
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # 16-byte stack alignment

    # Save arguments to non-volatile registers
    # RDI = nrows, RSI = ncols (unused), RDX = rowptr, RCX = col
    # R8 = val, R9 = x, Stack(56) = y
    movq    %rdi, %r15          # r15 = nrows
    movq    56(%rsp), %r14      # r14 = y
    movq    %rdx, %rbx          # rbx = rowptr
    movq    %rcx, %r12          # r12 = col
    movq    %r8, %r13           # r13 = val
    # r9 = x (remains in volatile register, preserved across inner loop)
    xorq    %r11, %r11          # r11 = row index i = 0

.Louter_loop:
    cmpq    %r11, %r15
    jge     .Louter_end         # if (i >= nrows) break

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rbx, %r11, 8), %rdx       # rdx = start = rowptr[i]
    movq    8(%rbx, %r11, 8), %rsi      # rsi = end   = rowptr[i+1]

    cmpq    %rdx, %rsi
    je      .Lrow_empty       # Empty row, sum remains 0

    # Initialize two accumulators to break dependency chain
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2

.Linner_loop:
    cmpq    %rdx, %rsi
    jle     .Linner_combine   # Loop exit condition (start >= end)

    # Check if at least 2 elements remain for unrolled loop
    leaq    2(%rdx), %rcx
    cmpq    %rcx, %rsi
    jl      .Linner_scalar_tail # Only 1 element left

.Linner_vector2:
    # Load column indices: col[idx], col[idx+1]
    movq    (%r12, %rdx, 8), %rax
    movq    8(%r12, %rdx, 8), %r8

    # Load values: val[idx], val[idx+1]
    vmovsd  (%r13, %rdx, 8), %xmm1
    vmovsd  8(%r13, %rdx, 8), %xmm3

    # Multiply by x[col]: val * x[col]
    vmulsd  (%r9, %rax, 8), %xmm1, %xmm1
    vmulsd  (%r9, %r8, 8), %xmm3, %xmm3

    # Accumulate
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    $2, %rdx
    leaq    2(%rdx), %rcx
    cmpq    %rcx, %rsi
    jge     .Linner_vector2   # Continue while (idx + 2 <= end)

    # Check for single remaining element
    cmpq    %rdx, %rsi
    jle     .Linner_combine

.Linner_scalar_tail:
    # Process last element
    movq    (%r12, %rdx, 8), %rax
    vmovsd  (%r13, %rdx, 8), %xmm1
    vmulsd  (%r9, %rax, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx

.Linner_combine:
    # Combine partial sums
    vaddsd  %xmm2, %xmm0, %xmm0

.Lrow_empty:
    # Store result y[i]
    vmovsd  %xmm0, (%r14, %r11, 8)
    incq    %r11
    jmp     .Louter_loop

.Louter_end:
    # Epilogue: restore stack and registers
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
