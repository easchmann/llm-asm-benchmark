    .text
    .globl spmv
    .type spmv, @function

# Function: spmv
# Input:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y
# Output: none (y is updated in place)

spmv:
    pushq %rbp
    movq  %rsp, %rbp

    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y pointer
    movq  16(%rbp), %r10        # y

    # Initialize outer loop counter i = 0
    xorl  %r11d, %r11d          # i = 0

.Louter_loop:
    cmpq  %rdi, %r11            # i < nrows
    jge   .Ldone

    # s = 0.0
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0.0

    # k = rowptr[i]
    movq  (%rdx,%r11,8), %r12   # r12 = rowptr[i]
    # k_end = rowptr[i+1]
    movq  8(%rdx,%r11,8), %r13  # r13 = rowptr[i+1]

    # If k >= k_end, skip inner loop
    cmpq  %r13, %r12
    jge   .Lstore

.Linner_loop:
    # Process 4 elements at a time using AVX2
    movq  %r13, %r14
    subq  %r12, %r14            # r14 = k_end - k
    cmpq  $4, %r14
    jl    .Lscalar_tail         # less than 4 remaining

    # Load 4 col indices
    vmovupd  (%rcx,%r12,8), %ymm1   # ymm1 = [col[k], col[k+1], col[k+2], col[k+3]] as 64-bit ints
    # Gather x values from these indices (AVX2 gather for double)
    vgatherqpd %ymm1, (%r9,%ymm1,8), %ymm2   # ymm2 = [x[col[k]], x[col[k+1]], x[col[k+2]], x[col[k+3]]]

    # Load 4 val values
    vmovupd  (%r8,%r12,8), %ymm3

    # Multiply and accumulate
    vmulpd   %ymm3, %ymm2, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0

    # Advance k by 4
    addq  $4, %r12
    jmp   .Linner_loop

.Lscalar_tail:
    # Handle remaining elements (0-3)
.Ltail_loop:
    cmpq  %r13, %r12
    jge   .Lstore

    # Load col[k]
    movq  (%rcx,%r12,8), %r15   # index
    # Load val[k]
    movsd (%r8,%r12,8), %xmm1
    # Load x[col[k]]
    movsd (%r9,%r15,8), %xmm2
    # Multiply and add
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq  %r12
    jmp   .Ltail_loop

.Lstore:
    # Store the sum to y[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0    # horizontal sum upper half
    vmovsd %xmm0, (%r10,%r11,8)

    # Increment i
    incq  %r11
    jmp   .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .size spmv, .-spmv
