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

    # Argument registers (System V AMD64 ABI):
    # RDI = nrows
    # RSI = ncols (unused in computation, but keep)
    # RDX = rowptr
    # RCX = col
    # R8  = val
    # R9  = x
    # [RSP+48] = y (after 6 pushes, RSP+48 = 6*8 = 48, plus return address? Actually after pushes, stack has return address then saved regs.
    # Let's compute: at entry, RSP points to return address. After 6 pushes, RSP points to saved R15. The 7th argument y is at RSP+56 (6*8 + 8 for return address).
    # But we can just load it before pushing or after. We'll load after pushes using offset from RSP.

    movq    %rdi, %r12          # r12 = nrows (loop counter)
    movq    %rdx, %r13          # r13 = rowptr
    movq    %rcx, %r14          # r14 = col
    movq    %r8,  %r15          # r15 = val
    movq    %r9,  %rbx          # rbx = x
    movq    56(%rsp), %rbp      # rbp = y (7th argument, 56 bytes above current RSP)

    # Outer loop over rows
    xorq    %rax, %rax          # row index i = 0
    testq   %r12, %r12
    jle     .Louter_done        # if nrows <= 0, skip (but nrows>=1 per spec)

.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%rax,8), %rsi         # rsi = rowptr[i] (start index)
    movq    8(%r13,%rax,8), %rdi        # rdi = rowptr[i+1] (end index)
    # Compute number of nonzeros in this row: end - start
    subq    %rsi, %rdi                  # rdi = nnz in row
    je      .Lrow_empty                 # if zero, y[i] = 0

    # Initialize accumulator to 0.0
    vxorpd  %xmm0, %xmm0, %xmm0         # xmm0 = sum = 0.0

    # Inner loop over nonzeros in row
    # rsi = current index k (start), rdi = count (nnz)
    # We'll use r10 as index register for val/col, but we can just use rsi.
    # rsi is start index, we'll increment it.
    # We'll unroll by 2 for better performance.
    movq    %rsi, %r10          # r10 = k
    testq   %rdi, %rdi
    jle     .Linner_done        # should not happen since je above

    # Check if we can do at least 2 iterations
    cmpq    $2, %rdi
    jl      .Linner_scalar      # if nnz == 1, go to scalar cleanup

.Linner_vector:
    # Process two nonzeros per iteration
    # Load val[k] and val[k+1]
    vmovsd  (%r15,%r10,8), %xmm1        # val[k]
    vmovsd  8(%r15,%r10,8), %xmm2       # val[k+1]
    # Load col[k] and col[k+1]
    movq    (%r14,%r10,8), %r11         # col[k]
    movq    8(%r14,%r10,8), %r8         # col[k+1]
    # Load x[col[k]] and x[col[k+1]]
    vmovsd  (%rbx,%r11,8), %xmm3        # x[col[k]]
    vmovsd  (%rbx,%r8,8), %xmm4         # x[col[k+1]]
    # Multiply
    vmulsd  %xmm3, %xmm1, %xmm1         # val[k] * x[col[k]]
    vmulsd  %xmm4, %xmm2, %xmm2         # val[k+1] * x[col[k+1]]
    # Add to accumulator
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $2, %r10
    subq    $2, %rdi
    cmpq    $2, %rdi
    jge     .Linner_vector

    # Handle remaining 1 element if any
    testq   %rdi, %rdi
    je      .Linner_done

.Linner_scalar:
    # Process one nonzero
    vmovsd  (%r15,%r10,8), %xmm1        # val[k]
    movq    (%r14,%r10,8), %r11         # col[k]
    vmovsd  (%rbx,%r11,8), %xmm2        # x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Linner_done:
    # Store sum to y[i]
    vmovsd  %xmm0, (%rbp,%rax,8)

.Lrow_empty:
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
