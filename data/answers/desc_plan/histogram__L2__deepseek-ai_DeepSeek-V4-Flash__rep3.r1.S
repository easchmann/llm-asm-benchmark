    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    movq    %rsi, %r12              # r12 = data pointer
    movq    %rcx, %r13              # r13 = hist base
    movq    %rdx, %r14              # r14 = nbins (unused but saved for clarity)
    movq    %rdi, %rax              # rax = n
    leaq    (%rsi,%rax,8), %r10     # r10 = end of data (not used directly)

    # Check if fewer than 4 elements
    cmpq    $4, %rdi
    jl      .Lscalar_tail

    # Vector processing: r15 = n / 4 iterations
    movq    %rdi, %r15
    shrq    $2, %r15                # r15 = n >> 2

    # Prepare increment vector (all ones 64-bit) in ymm0
    vpcmpeqd %ymm0, %ymm0, %ymm0    # all ones
    vpsllq   $63, %ymm0, %ymm0      # shift left 63 -> 0x8000...
    vpsrlq   $63, %ymm0, %ymm0      # shift right 63 -> 1
    # Now ymm0 = [1,1,1,1] (64-bit lanes)

    # Prepare mask for gather/scatter: set lower 4 64-bit lanes to all ones
    # We need a mask with bits [3:0] set, i.e., 0x0F in the low byte
    movl    $0x0F, %eax
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1       # All lanes = 0x0F, but gather/scatter uses low 64 bits only

.Lvector_loop:
    # Load 4 indices (64-bit each) from data into ymm2
    vmovdqu  (%r12), %ymm2

    # Gather 4 counts from hist using ymm2 as offsets.
    # Mask is in ymm1 (low 4 bits set)
    vpgatherqq %ymm1, (%r13,%ymm2,8), %ymm3

    # Add 1 to each gathered count
    vpaddq   %ymm0, %ymm3, %ymm3

    # Scatter back to hist using same indices.
    # Operands: mask, source, memory
    vpscatterqq %ymm1, %ymm3, (%r13,%ymm2,8)

    # Advance pointer
    addq     $32, %r12

    # Decrement iteration counter and loop
    decq     %r15
    jnz      .Lvector_loop

.Lscalar_tail:
    # Remaining elements = n & 3
    movl    %edi, %r9d
    andl    $3, %r9d
    jz      .Ldone

.Lscalar_loop:
    movq    (%r12), %rax            # load data index
    movq    (%r13,%rax,8), %rbx     # load current hist count
    incq    %rbx
    movq    %rbx, (%r13,%rax,8)     # store back
    addq    $8, %r12
    decl    %r9d
    jnz     .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size histogram, .-histogram
