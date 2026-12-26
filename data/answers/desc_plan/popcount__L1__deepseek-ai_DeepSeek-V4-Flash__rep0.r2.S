    .text
    .globl popcount

popcount:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Save original arguments
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = a
    movq    %rdx, %r14          # r14 = counts

    # Compute vector_count = n / 4
    movq    %rdi, %rax
    shrq    $2, %rax            # rax = vector_count
    movq    %rax, %rbx          # rbx = loop counter for vector loop

    testq   %rax, %rax
    jz      .scalar_loop        # if vector_count == 0, skip vector loop

    # Vector loop: process 4 elements per iteration
    xorl    %ecx, %ecx          # ecx = byte offset (j * 32)
.vector_loop:
    vmovdqu (%r13,%rcx), %ymm0  # load 4 unsigned longs from a

    # Extract and popcount each 64-bit lane, store results
    vpextrq $0, %xmm0, %r8
    popcnt  %r8, %r8
    movq    %r8, (%r14,%rcx)

    vpextrq $1, %xmm0, %r8
    popcnt  %r8, %r8
    movq    %r8, 8(%r14,%rcx)

    # For upper 128 bits, extract to xmm1 first
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %r8
    popcnt  %r8, %r8
    movq    %r8, 16(%r14,%rcx)

    vpextrq $1, %xmm1, %r8
    popcnt  %r8, %r8
    movq    %r8, 24(%r14,%rcx)

    # Advance pointer offset
    addq    $32, %rcx
    decq    %rbx
    jnz     .vector_loop

.scalar_loop:
    # Compute remainder = n & 3
    movq    %r12, %rax
    andq    $3, %rax
    movq    %rax, %rbx          # rbx = remainder counter

    # Compute start offset for scalar loop = vector_count * 4 * 8
    movq    %r12, %rax
    shrq    $2, %rax
    shlq    $5, %rax            # vector_count * 32
    addq    %rax, %r13          # a += vector_count * 4 * 8
    addq    %rax, %r14          # counts += vector_count * 4 * 8

    # Scalar loop for remainder
    xorl    %ecx, %ecx          # ecx = index i
.scalar_iter:
    testq   %rbx, %rbx
    jz      .done
    movq    (%r13,%rcx,8), %r8
    popcnt  %r8, %r8
    movq    %r8, (%r14,%rcx,8)
    incq    %rcx
    decq    %rbx
    jmp     .scalar_iter

.done:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
