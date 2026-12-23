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
    movq    %rdi, %r10              # r10 = n (will compute end later)

    # Check if fewer than 4 elements
    cmpq    $4, %rdi
    jl      .Lscalar_tail

    # Vector processing: r15 = n / 4 iterations
    movq    %rdi, %r15
    shrq    $2, %r15                # r15 = n >> 2

    # Prepare increment vector: all ones in 64-bit lanes
    vpcmpeqd %ymm0, %ymm0, %ymm0    # all ones
    vpsllq   $63, %ymm0, %ymm0      # shift left 63 -> 0x8000...
    vpsrlq   $63, %ymm0, %ymm0      # shift right 63 -> 1

    # Prepare mask: lower 4 bits set (4 lanes)
    movl    $0x0F, %eax
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1       # All lanes = 0x0F (only low 64 bits used)

    # Compute end pointer = data + n*8
    leaq    (%r12,%r10,8), %r10

.Lvector_loop:
    # Load 4 indices (64-bit each) from data
    vmovdqu  (%r12), %ymm2

    # Gather 4 counts from hist
    vpgatherqq %ymm1, (%r13,%ymm2,8), %ymm3

    # Add 1 to each lane
    vpaddq   %ymm0, %ymm3, %ymm3

    # Scatter back – note AT&T operand order: opcode source, mask, memory
    vpscatterqq %ymm3, %ymm1, (%r13,%ymm2,8)

    # Advance pointer
    addq     $32, %r12

    # Loop until pointer reaches end
    cmpq     %r10, %r12
    jne      .Lvector_loop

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
