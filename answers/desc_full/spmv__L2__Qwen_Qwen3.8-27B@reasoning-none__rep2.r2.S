    .text
    .globl spmv
    .type spmv, @function
    .p2align 4

# System V x86-64 calling convention:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp] = y

spmv:
    # Save the stack frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # y was at [rsp] on entry. After pushing rbp and 5 registers (40 bytes),
    # y is at [rbp-40].
    movq    -40(%rbp), %r10    # r10 = y pointer

    # Registers:
    # rbx = nrows
    # r11 = row index i
    # r12 = start index (rowptr[i])
    # r13 = end index (rowptr[i+1])
    # r14 = current nonzero index k
    # r15 = temp
    # rdx = rowptr (caller-saved, but we can use it since we won't call functions)
    # rcx = col
    # r8  = val
    # r9  = x

    movq    %rdi, %rbx         # rbx = nrows

    # Outer loop: i = 0 to nrows-1
    xorl    %r11d, %r11d       # i = 0

    .Lrow_loop:
    # load start and end
    movq    (%rdx,%r11,8), %r12    # r12 = start = rowptr[i]
    movq    8(%rdx,%r11,8), %r13   # r13 = end = rowptr[i+1]

    # Accumulator for y[i]
    xorpd   %xmm0, %xmm0

    # Inner loop over nonzeros k = r12 to r13-1
    movq    %r12, %r14         # r14 = k

    .Linner_loop:
    cmpq    %r13, %r14
    je      .Linner_done

    # Load column index
    movq    (%rcx,%r14,8), %r15    # r15 = col[k]
    
    # Load x[col[k]]
    movsd   (%r9,%r15,8), %xmm1    # xmm1 = x[col[k]]
    
    # Load val[k]
    movsd   (%r8,%r14,8), %xmm2    # xmm2 = val[k]
    
    # Multiply
    mulsd   %xmm1, %xmm2           # xmm2 = val[k] * x[col[k]]
    
    # Add to accumulator
    addsd   %xmm2, %xmm0           # xmm0 += product

    incq    %r14
    jmp     .Linner_loop

    .Linner_done:

    # Store y[i]
    movsd   %xmm0, (%r10,%r11,8)

    # Next row
    incq    %r11
    cmpq    %rbx, %r11
    jl      .Lrow_loop

    # Epilogue
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spmv, .-spmv
