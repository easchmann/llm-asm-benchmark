.globl spmv
.type spmv, @function

spmv:
    # ------------------------------------------------------------
    # Prologue
    # ------------------------------------------------------------
    # Load 7th argument (y) from stack BEFORE pushing callee-saved regs
    movq    8(%rsp), %r13           # y = [RSP+8]

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments into callee-saved registers
    movq    %rdi, %r12              # nrows
    movq    %rdx, %r14              # rowptr
    movq    %rcx, %r15              # col
    movq    %r8,  %rbx              # val
    movq    %r9,  %rbp              # x
    # r13 already holds y

    # Initialize mask for vgatherdpd (all 4 lanes enabled)
    vpcmpeqd %ymm6, %ymm6, %ymm6    # ymm6 = 0xFFFFFFFF in each 32-bit lane (high bit of each 64-bit lane = 1)

    # Initialize outer loop counter i = 0
    xorq    %rax, %rax

.L_outer_loop:
    # Check if i >= nrows
    cmpq    %r12, %rax
    jge     .L_outer_end

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r14,%rax,8), %rdx     # start = rowptr[i]
    movq    8(%r14,%rax,8), %rcx    # end   = rowptr[i+1]

    # Check for empty row
    cmpq    %rcx, %rdx
    je      .L_zero_row

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    vxorpd  %xmm4, %xmm4, %xmm4     # scalar accumulator = 0

    # Set k = start
    movq    %rdx, %r8               # k = start

    # Compute number of full 4-element chunks: (end - start) / 4
    movq    %rcx, %r9
    subq    %r8, %r9                # r9 = end - start
    shrq    $2, %r9                 # r9 = (end - start) / 4

    # If no full chunks, skip vector loop
    testq   %r9, %r9
    jz      .L_scalar_loop

.L_vector_loop:
    # Load 4 column indices (64-bit each) into YMM1
    vmovdqu (%r15,%r8,8), %ymm1     # ymm1 = col[k..k+3] (4 x 64-bit)

    # Convert 4x64-bit indices to 4x32-bit in XMM1 (AVX2 vpmovq2dq)
    vpmovq2dq %ymm1, %xmm1          # xmm1 = packed 32-bit indices

    # Gather 4 x values using 32-bit indices with scale=8 (sizeof(double))
    vgatherdpd (%rbp, %xmm1, 8), %ymm6, %ymm2

    # Load 4 val elements
    vmovupd (%rbx,%r8,8), %ymm3     # ymm3 = val[k..k+3]

    # Multiply: x * val
    vmulpd  %ymm3, %ymm2, %ymm2

    # Accumulate
    vaddpd  %ymm2, %ymm0, %ymm0

    # Advance k by 4
    addq    $4, %r8

    # Decrement chunk counter
    decq    %r9
    jnz     .L_vector_loop

.L_scalar_loop:
    # Process remaining 0-3 elements
    cmpq    %rcx, %r8
    jge     .L_reduce

    # Load col[k]
    movq    (%r15,%r8,8), %r9

    # Load val[k]
    movsd   (%rbx,%r8,8), %xmm0

    # Load x[col[k]]
    movsd   (%rbp,%r9,8), %xmm1

    # Multiply
    mulsd   %xmm1, %xmm0

    # Accumulate
    addsd   %xmm0, %xmm4

    incq    %r8
    jmp     .L_scalar_loop

.L_reduce:
    # Horizontal reduction of ymm0 (4 doubles -> 1 double)
    vextractf128 $1, %ymm0, %xmm5   # xmm5 = high 128 bits of ymm0
    vaddpd  %xmm5, %xmm0, %xmm0     # xmm0 = low + high
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add: xmm0[0] += xmm0[1]
    addsd   %xmm0, %xmm4            # add vector sum to scalar accumulator

    # Store result y[i] = xmm4
    movsd   %xmm4, (%r13,%rax,8)

    jmp     .L_next_row

.L_zero_row:
    # Store 0.0 for empty row
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r13,%rax,8)

.L_next_row:
    incq    %rax
    jmp     .L_outer_loop

.L_outer_end:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
