.globl spmv
.type spmv, @function
spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # RDI = nrows
    # RSI = ncols (unused)
    # RDX = rowptr
    # RCX = col
    # R8  = val
    # R9  = x
    # 7th argument (y) on stack at 8(%rsp) at function entry.
    # After 6 pushes (48 bytes), return address at 48(%rsp), y at 56(%rsp).

    movq    %rdi, %r10            # nrows -> loop counter (caller-saved)
    movq    %rdx, %r12            # rowptr
    movq    %rcx, %r13            # col
    movq    %r8,  %r14            # val
    movq    %r9,  %r15            # x
    movq    56(%rsp), %rbp        # y
    xorq    %rbx, %rbx            # row index i = 0

    # Prepare mask for vgatherqpd (all ones)
    vxorpd  %ymm7, %ymm7, %ymm7
    vcmpeqpd %ymm7, %ymm7, %ymm7  # ymm7 = 0xFFFFFFFFFFFFFFFF...

.Lrow_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12, %rbx, 8), %rax         # rowptr[i]
    movq    8(%r12, %rbx, 8), %rdx        # rowptr[i+1]
    subq    %rax, %rdx                    # len = rowptr[i+1] - rowptr[i]
    jz      .Lzero_row

    # Set up pointers for this row
    leaq    (%r13, %rax, 8), %rsi         # col_base = col + rowptr[i]*8
    leaq    (%r14, %rax, 8), %rdi         # val_base = val + rowptr[i]*8

    # Initialize accumulators
    vxorpd  %ymm4, %ymm4, %ymm4           # vector accumulator (4 doubles)
    vxorpd  %xmm6, %xmm6, %xmm6           # scalar accumulator for remainder

    # Process chunks of 4
    movq    %rdx, %r8
    shrq    $2, %r8                         # r8 = len / 4
    jz      .Lremainder

.Lvec_loop:
    vmovdqu (%rsi), %ymm1                 # load 4 column indices (long)
    vgatherqpd (%r15, %ymm1, 8), %ymm7, %ymm0  # load x[col] (4 doubles) with mask
    vmovdqu (%rdi), %ymm2                 # load 4 values
    vmulpd  %ymm2, %ymm0, %ymm3           # multiply
    vaddpd  %ymm3, %ymm4, %ymm4           # accumulate
    addq    $32, %rsi                     # advance col_base by 4*8
    addq    $32, %rdi                     # advance val_base by 4*8
    decq    %r8
    jnz     .Lvec_loop

.Lremainder:
    andq    $3, %rdx                      # remainder = len % 4
    jz      .Lhadd

.Lscalar_loop:
    movq    (%rsi), %rax                  # load column index
    vmovsd  (%r15, %rax, 8), %xmm0        # load x[col]
    vmovsd  (%rdi), %xmm1                 # load val
    vmulsd  %xmm1, %xmm0, %xmm0           # multiply
    vaddsd  %xmm0, %xmm6, %xmm6           # accumulate scalar
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .Lscalar_loop

.Lhadd:
    # Horizontal add of ymm4 (4 doubles) -> xmm4
    vextractf128 $1, %ymm4, %xmm5         # high 128 bits
    vaddpd  %xmm5, %xmm4, %xmm4           # add high to low
    vhaddpd %xmm4, %xmm4, %xmm4           # haddpd: sum pairs
    # Add scalar remainder
    vaddsd  %xmm6, %xmm4, %xmm4

.Lstore:
    vmovsd  %xmm4, (%rbp, %rbx, 8)        # y[i] = sum
    jmp     .Lnext_row

.Lzero_row:
    vxorpd  %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp, %rbx, 8)        # y[i] = 0

.Lnext_row:
    incq    %rbx
    decq    %r10
    jnz     .Lrow_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size spmv, .-spmv
