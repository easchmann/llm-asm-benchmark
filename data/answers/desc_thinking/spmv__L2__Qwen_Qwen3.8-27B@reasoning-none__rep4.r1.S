# x86-64 Linux, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Computes y = M*x where M is in CSR format.

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register allocation:
    #   %rdi = nrows
    #   %rsi = ncols (not needed for computation, but preserve for safety)
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   %r10 = y
    #
    # We'll use:
    #   %r12 = rowptr (rdx)
    #   %r13 = col (rcx)
    #   %r14 = val (r8)
    #   %r15 = x (r9)
    #   %rbx = y (r10)
    #   %rax = i (row index)
    #   %rcx = k_start (rowptr[i])
    #   %rdx = k_end (rowptr[i+1])
    #   %rdi = k (current nonzero index in inner loop)
    #   %xmm0 = accumulator

    movq    %rdx, %r12       # r12 = rowptr
    movq    %rcx, %r13       # r13 = col
    movq    %r8,  %r14       # r14 = val
    movq    %r9,  %r15       # r15 = x
    movq    %r10, %rbx       # rbx = y

    xorl    %eax, %eax       # i = 0

.Lrow_loop:
    # Check if i >= nrows
    cmpq    %rdi, %rax       # Wait, rdi is nrows
    # Actually rdi was nrows. Let me use rdi for nrows comparison.
    # But we need to preserve the outer loop properly.
    
    # Let me re-think: use rdi as nrows (it's an input, we can use it)
    # i is in rax, compare with nrows in... let me save nrows somewhere.
    
    # Actually, I'll just use rsi for ncols (not needed) and keep rdi for nrows.
    # Let me reload: rdi = nrows is still valid since we haven't modified it.
    
    cmpq    %rdi, %rax
    jge     .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12,%rax,8), %rcx    # rcx = rowptr[i]
    movq    8(%r12,%rax,8), %rdx   # rdx = rowptr[i+1]

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # Inner loop: for k from rcx to rdx-1
    movq    %rcx, %rdi            # rdi = k (current)

.Linner_loop:
    cmpq    %rdx, %rdi
    jge     .Lstore_result

    # Load col index
    movq    (%r13,%rdi,8), %rsi   # rsi = col[k]
    
    # Load val[k]
    movsd   (%r14,%rdi,8), %xmm1  # xmm1 = val[k]
    
    # Load x[col[k]]
    movsd   (%r15,%rsi,8), %xmm2  # xmm2 = x[col[k]]
    
    # Multiply and accumulate
    mulsd   %xmm2, %xmm1           # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           # xmm0 += val[k] * x[col[k]]
    
    incq    %rdi
    jmp     .Linner_loop

.Lstore_result:
    # Store y[i] = xmm0
    movsd   %xmm0, (%rbx,%rax,8)
    
    # Next row
    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
