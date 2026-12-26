    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Args at entry:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # [%rsp+8] = y

    # Save callee-saved regs and set up frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 5 pushes, rsp has moved by 4+40=44? No: pushq %rbp (8), then 5 more pushq (5*8=40), total 48.
    # Let me count: pushq %rbp, pushq %rbx, pushq %r12, pushq %r13, pushq %r14, pushq %r15 = 6 pushes = 48 bytes.
    # y is at original rsp + 8. Now rsp = orig_rsp - 48. So y is at rsp + 48 + 8 = rsp + 56.

    movq    56(%rsp), %r15   # y -> r15

    # rdi = nrows, keep in rdi for now
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x

    # Outer loop: i = 0; i < nrows; i++
    # Use r12 as row index i
    xorl    %r12d, %r12d     # i = 0

    # Check if nrows > 0 (guaranteed by problem, but good practice)
    cmpq    $0, %rdi
    jle     .Ldone

.Louter_loop:
    # For row i:
    # start = rowptr[i]
    # end   = rowptr[i+1]
    # Compute sum = 0
    # for k = start; k < end; k++:
    #     sum += val[k] * x[col[k]]
    # y[i] = sum

    # Load rowptr[i] and rowptr[i+1]
    leaq    0(,%r12,8), %rax
    movq    (%rdx,%rax), %rbx      # rbx = rowptr[i] = start
    leaq    1(,%r12,8), %rax
    movq    (%rdx,%rax), %r13      # r13 = rowptr[i+1] = end

    # Sum accumulator
    xorpd   %xmm0, %xmm0           # sum = 0 (double)

    # Inner loop: k from rbx to r13-1
    # r14 = k
    movq    %rbx, %r14             # k = start

    # If start >= end, skip inner loop
    cmpq    %r13, %rbx
    jge     .Linner_done

.Linner_loop:
    # Load col[k]
    leaq    0(,%r14,8), %rax
    movq    (%rcx,%rax), %rax      # rax = col[k]

    # Load x[col[k]]
    # x is at r9, x[col[k]] is at r9 + rax*8
    leaq    0(,%rax,8), %rax
    movsd   (%r9,%rax), %xmm1      # xmm1 = x[col[k]]

    # Load val[k]
    leaq    0(,%r14,8), %rax
    movsd   (%r8,%rax), %xmm2      # xmm2 = val[k]

    # sum += xmm1 * xmm2
    mulsd   %xmm2, %xmm1           # xmm1 = x[col[k]] * val[k]
    addsd   %xmm1, %xmm0           # sum += product

    incq    %r14                   # k++
    cmpq    %r13, %r14
    jl      .Linner_loop

.Linner_done:
    # Store sum to y[i]
    leaq    0(,%r12,8), %rax
    movsd   %xmm0, (%r15,%rax)

    # i++
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, . - spmv
    .previous
