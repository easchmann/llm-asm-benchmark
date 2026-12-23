.section .text
.global spmv
.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
spmv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 7th argument (y) on stack at 16(%rbp)
    movq    16(%rbp), %r10        # r10 = y

    # Register allocation:
    # r11 = row index i
    # r12 = start (rowptr[i])
    # r13 = end   (rowptr[i+1])
    # r14 = loop counter / scalar index
    # rax, rbx = temporaries

    xorq    %r11, %r11            # i = 0

.row_loop:
    cmpq    %rdi, %r11
    jge     .done                 # if i >= nrows, exit

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %r11, 8), %r12     # start = rowptr[i]
    movq    8(%rdx, %r11, 8), %r13    # end   = rowptr[i+1]

    cmpq    %r12, %r13
    je      .empty_row              # empty row

    # Vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0

    # Compute number of 4-element chunks
    movq    %r13, %rax
    subq    %r12, %rax              # rax = end - start
    shrq    $2, %rax                # rax = number of chunks
    testq   %rax, %rax
    jz      .scalar_loop            # no full chunks

    xorq    %r14, %r14              # chunk index = 0

.vec_loop:
    # Compute element index = start + r14*4
    leaq    (%r12, %r14, 4), %rbx   # rbx = start + 4*chunk

    # Load 4 column indices (long) from col
    vmovdqu (%rcx, %rbx, 8), %ymm1  # ymm1 = col[element_index : element_index+3]

    # Gather 4 x values
    vgatherdpd (%r9, %ymm1, 8), %ymm2   # ymm2 = x[col[...]]

    # Load 4 values from val
    vmovdqu (%r8, %rbx, 8), %ymm3       # ymm3 = val[...]

    # Multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %r14
    cmpq    %rax, %r14
    jne     .vec_loop

    # Remaining scalar elements start at start + r14*4
    leaq    (%r12, %r14, 4), %r14   # r14 = scalar start index

.scalar_loop:
    cmpq    %r13, %r14
    jge     .horizontal_sum

    # Scalar: y[i] += val[j] * x[col[j]]
    movq    (%rcx, %r14, 8), %rax       # rax = col[j]
    movsd   (%r9, %rax, 8), %xmm1       # xmm1 = x[col[j]]
    mulsd   (%r8, %r14, 8), %xmm1       # xmm1 *= val[j]
    vaddsd  %xmm1, %xmm0, %xmm0         # add to low lane of ymm0
    incq    %r14
    jmp     .scalar_loop

.horizontal_sum:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0         # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0         # horizontal add (xmm0[0] += xmm0[1])

    # Store result to y[i]
    movsd   %xmm0, (%r10, %r11, 8)
    jmp     .next_row

.empty_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r10, %r11, 8)

.next_row:
    incq    %r11
    jmp     .row_loop

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
