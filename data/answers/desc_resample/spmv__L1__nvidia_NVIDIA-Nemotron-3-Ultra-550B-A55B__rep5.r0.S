.section .text
.globl spmv
.type spmv, @function

spmv:
    # Load the 7th argument (y) from the stack
    movq    8(%rsp), %r10           # y = 7th argument

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # RDI = nrows
    # RSI = ncols (unused)
    # RDX = rowptr
    # RCX = col
    # R8  = val
    # R9  = x
    # R10 = y
    # RBX = row index i
    # R11 = start index (rowptr[i])
    # R12 = len (rowptr[i+1] - rowptr[i])
    # R13 = vector loop count (len/4)
    # R14 = loop index (vector or scalar)
    # R15 = base address of col for current row (col + start*8)
    # R11 later reused as base address of val for current row (val + start*8)

    xorq    %rbx, %rbx              # i = 0

.Lrow_loop:
    cmpq    %rdi, %rbx
    jge     .Lrow_done

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %rbx, 8), %r11   # start = rowptr[i]
    movq    8(%rdx, %rbx, 8), %r12  # end = rowptr[i+1]
    subq    %r11, %r12              # len = end - start
    jbe     .Lrow_empty             # if len <= 0, row is empty

    # Initialize vector accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0.0 (4 lanes)

    # Compute base addresses for col and val arrays for this row
    leaq    (%rcx, %r11, 8), %r15   # R15 = col + start*8
    leaq    (%r8,  %r11, 8), %r11   # R11 = val + start*8 (reuse R11)

    # Number of full vectors (4 elements each)
    movq    %r12, %r13
    shrq    $2, %r13                # R13 = len / 4
    testq   %r13, %r13
    jz      .Lremainder

    # Vector loop
    xorq    %r14, %r14              # vector index j = 0
.Lvector_loop:
    # Load 4 column indices (64-bit each) into ymm1
    vmovdqu (%r15, %r14, 32), %ymm1

    # Load 4 values into ymm2
    vmovupd (%r11, %r14, 32), %ymm2

    # Prepare mask register for gather (all ones)
    vpcmpeqq %ymm3, %ymm3, %ymm3    # ymm3 = all ones (mask)

    # Gather 4 x values using 64-bit indices in ymm1, scale=8, base=R9 (x)
    vgatherqpd (%r9, %ymm1, 8), %ymm3

    # Multiply val * x
    vmulpd  %ymm2, %ymm3, %ymm3

    # Accumulate
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %r14
    cmpq    %r13, %r14
    jl      .Lvector_loop

    # Handle remainder elements (0-3)
.Lremainder:
    # R14 = vector_count * 4 (element offset)
    movq    %r13, %r14
    shlq    $2, %r14

.Lscalar_loop:
    cmpq    %r12, %r14
    jge     .Lhorizontal_add

    # Load column index and value
    movq    (%r15, %r14, 8), %r13       # col[index]
    movsd   (%r11, %r14, 8), %xmm1      # val[index]
    movsd   (%r9, %r13, 8), %xmm2       # x[col[index]]
    mulsd   %xmm1, %xmm2                # val * x
    vaddsd  %xmm2, %xmm0, %xmm0         # add to low lane of accumulator

    incq    %r14
    jmp     .Lscalar_loop

.Lhorizontal_add:
    # Sum the 4 lanes of ymm0
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0         # add high to low (now 2 sums in xmm0)
    vhaddpd %xmm0, %xmm0, %xmm0         # horizontal add -> sum in low 64 bits

    # Store result to y[i]
    movsd   %xmm0, (%r10, %rbx, 8)

    jmp     .Lnext_row

.Lrow_empty:
    # Empty row: y[i] = 0
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r10, %rbx, 8)

.Lnext_row:
    incq    %rbx
    jmp     .Lrow_loop

.Lrow_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
