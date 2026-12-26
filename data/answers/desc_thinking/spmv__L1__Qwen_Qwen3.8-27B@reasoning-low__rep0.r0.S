.text
.globl spmv
.type spmv, @function

spmv:
    # System V AMD64 ABI arguments:
    # %rdi = nrows, %rsi = ncols, %rdx = rowptr, %rcx = col
    # %r8  = val,  %r9   = x,     8(%rsp) = y

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16

    # Set up working registers
    movq    %rdi, %r10        # nrows
    movq    %rdx, %r12        # rowptr
    movq    %rcx, %r13        # col
    movq    %r8,  %r14        # val
    movq    %r9,  %r15        # x
    movq    56(%rsp), %r16   # y

    # Precompute (x_base >> 3) broadcast into xmm5
    # so that (col[i] + x_base/8) * 8 == x_base + col[i]*8 == &x[col[i]]
    movq    %r15, %rax
    shrq    $3, %rax
    vpbroadcastq %rax, %xmm5

    # Outer loop over rows
    xorq    %rax, %rax       # i = 0

.row_loop:
    cmpq    %r10, %rax
    jge     .done

    movq    %rax, %rbx       # save row index i (rax will be clobbered)

    # Load row boundaries
    movq    (%r12, %rax*8), %rcx     # start = rowptr[i]
    movq    8(%r12, %rax*8), %rdx    # end   = rowptr[i+1]

    # Zero the accumulator
    vxorpd  %xmm0, %xmm0, %xmm0

    # count = end - start
    subq    %rcx, %rdx

    # Inner loop: process 2 nonzeros at a time
    .inner_loop:
        cmpq    $2, %rdx
        jl      .inner_tail

        # Load two column indices
        vmovupd (%r13, %rcx*8), %xmm1

        # Form addresses: (col + x_base/8), will be scaled by 8 in gather
        vpaddq  %xmm5, %xmm1, %xmm1

        # Gather the corresponding x values
        vpgatherqq %xmm2, %xmm1, 8

        # Load two matrix values
        vmovupd (%r14, %rcx*8), %xmm3

        # Multiply and accumulate
        vmulpd  %xmm2, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0

        addq    $2, %rcx
        subq    $2, %rdx
        jmp     .inner_loop

    .inner_tail:
        testq   %rdx, %rdx
        jz      .reduce_row

        # Handle the single remaining nonzero scalar
        movq    (%r13, %rcx*8), %rax      # col index
        movsd   (%r15, %rax*8), %xmm1     # x[col]
        movsd   (%r14, %rcx*8), %xmm2     # val
        vmulpd  %xmm1, %xmm2, %xmm2       # val * x[col]
        vaddsd  %xmm2, %xmm0, %xmm0       # add to lane 0

    .reduce_row:
        # Horizontal sum: xmm0[0] + xmm0[1]
        vpermilpd $1, %xmm0, %xmm1
        vaddpd   %xmm1, %xmm0, %xmm0

        # Store result to y[i]
        movsd   %xmm0, (%r16, %rbx*8)

        addq    $1, %rax
        jmp     .row_loop

    .done:
        vzeroupper
        popq    %r16
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

.size spmv, .-spmv
