.section .text
.globl spmv
.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# RDI = nrows, RSI = ncols, RDX = rowptr, RCX = col, R8 = val, R9 = x
# [RSP+8] = y

spmv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers for preservation
    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %r13      # r13 = rowptr
    movq    %rcx, %r14      # r14 = col
    movq    %r8,  %r15      # r15 = val
    movq    %r9,  %rbp      # rbp = x
    # y is the 7th argument, located at 8(%rsp) *after* the return address,
    # but *before* we pushed rbp, rbx, r12, r13, r14, r15 (6 registers = 48 bytes).
    # So y is at 48 + 8 = 56(%rsp) relative to current RSP.
    movq    56(%rsp), %rbx  # rbx = y

    # Check if nrows == 0 (though spec says >= 1)
    testq   %r12, %r12
    jle     .L_done

    # Initialize loop variables
    xorq    %rax, %rax      # rax = i (row index)

.L_outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%rax,8), %rdi       # rdi = rowptr[i]
    movq    8(%r13,%rax,8), %rsi      # rsi = rowptr[i+1]

    # Check if row is empty
    cmpq    %rdi, %rsi
    je      .L_empty_row

    # Initialize sum for this row
    vxorpd  %xmm1, %xmm1, %xmm1       # xmm1 = sum = 0.0
    vxorpd  %xmm2, %xmm2, %xmm2       # xmm2 = sum2 = 0.0

    # Check if we have at least 2 elements to process with vectorization
    movq    %rdi, %rcx                # rcx = k (index into col/val)
    subq    %rdi, %rsi                # rsi = rowptr[i+1] - rowptr[i] = row length
    cmpq    $2, %rsi
    jl      .L_scalar_loop

    # Vectorized loop: process 2 elements per iteration
    # We use two independent accumulators to reduce dependency chain
    .L_vector_loop:
        # Load col[k] and col[k+1]
        movq    (%r14,%rcx,8), %rdx       # rdx = col[k]
        movq    8(%r14,%rcx,8), %r8       # r8 = col[k+1]

        # Load x[col[k]] and x[col[k+1]]
        vmovsd  (%rbp,%rdx,8), %xmm3      # xmm3 = x[col[k]]
        vmovsd  (%rbp,%r8,8),  %xmm4      # xmm4 = x[col[k+1]]

        # Load val[k] and val[k+1]
        vmovsd  (%r15,%rcx,8), %xmm5      # xmm5 = val[k]
        vmovsd  8(%r15,%rcx,8), %xmm6     # xmm6 = val[k+1]

        # Multiply and accumulate
        vmulsd  %xmm3, %xmm5, %xmm3       # xmm3 = val[k] * x[col[k]]
        vmulsd  %xmm4, %xmm6, %xmm4       # xmm4 = val[k+1] * x[col[k+1]]

        vaddsd  %xmm3, %xmm1, %xmm1       # sum1 += val[k] * x[col[k]]
        vaddsd  %xmm4, %xmm2, %xmm2       # sum2 += val[k+1] * x[col[k+1]]

        addq    $2, %rcx                  # k += 2
        cmpq    %rsi, %rcx                # compare k with row length
        jne     .L_vector_loop

    # Combine the two partial sums
    vaddsd  %xmm2, %xmm1, %xmm1

    # Handle odd element if row length is odd
    testq   $1, %rsi
    je      .L_store_result

    # Process last element (scalar)
    movq    (%r14,%rcx,8), %rdx           # rdx = col[k]
    vmovsd  (%rbp,%rdx,8), %xmm3          # xmm3 = x[col[k]]
    vmovsd  (%r15,%rcx,8), %xmm4          # xmm4 = val[k]
    vmulsd  %xmm3, %xmm4, %xmm3           # xmm3 = val[k] * x[col[k]]
    vaddsd  %xmm3, %xmm1, %xmm1           # sum += ...
    jmp     .L_store_result

.L_scalar_loop:
    # Scalar loop for short rows (length 1)
    movq    (%r14,%rcx,8), %rdx           # rdx = col[k]
    vmovsd  (%rbp,%rdx,8), %xmm3          # xmm3 = x[col[k]]
    vmovsd  (%r15,%rcx,8), %xmm4          # xmm4 = val[k]
    vmulsd  %xmm3, %xmm4, %xmm3           # xmm3 = val[k] * x[col[k]]
    vaddsd  %xmm3, %xmm1, %xmm1           # sum += ...

.L_store_result:
    vmovsd  %xmm1, (%rbx,%rax,8)          # y[i] = sum

.L_empty_row:
    # Handle empty row
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax,8)          # y[i] = 0.0

    # Next row
    incq    %rax
    cmpq    %r12, %rax
    jne     .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
