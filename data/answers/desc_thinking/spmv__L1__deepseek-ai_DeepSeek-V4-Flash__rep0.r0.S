    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   (stack) = y

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                    # align stack

    movq    %rdi, %r14                  # r14 = nrows
    movq    %rsi, %r15                  # r15 = ncols
    movq    %rdx, %rbx                  # rbx = rowptr
    movq    %rcx, %r12                  # r12 = col
    movq    %r8,  %r13                  # r13 = val
    movq    %r9,  %r11                  # r11 = x
    movq    40(%rsp), %r10              # r10 = y

    xorl    %r8d, %r8d                  # row index i = 0

.Lrow_loop:
    cmpq    %r14, %r8
    jge     .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rbx,%r8,8), %r9           # start = rowptr[i]
    movq    8(%rbx,%r8,8), %rax         # end = rowptr[i+1]

    # Initialize sum to 0
    xorpd   %xmm0, %xmm0

    # Check if empty row
    cmpq    %rax, %r9
    jge     .Lstore_sum

    # Store column start pointer
    movq    %r9, %rdx
    movq    %r12, %rcx                  # col base
    movq    %r13, %rsi                  # val base
    movq    %r11, %rdi                  # x base

    # Process elements in groups of 4 (if available)
    movq    %rax, %r8
    subq    %rdx, %r8                   # k_count = end - start
    movq    %r8, %rbx
    shrq    $2, %rbx                    # groups of 4

    cmpq    $0, %rbx
    je      .Lscalar_loop

.Lvector_loop:
    # Process 4 elements: sum += val[k]*x[col[k]] for k = 0..3
    xorps   %xmm1, %xmm1            # sum vector

    # 4 loads for col, 4 loads for val, then gather
    movq    0(%rcx,%rdx,8), %r12
    movq    8(%rcx,%rdx,8), %r13
    movq    16(%rcx,%rdx,8), %r14
    movq    24(%rcx,%rdx,8), %r15

    # Gather x values
    vmovsd  (%rdi,%r12,8), %xmm2
    vmovsd  (%rdi,%r13,8), %xmm3
    vmovsd  (%rdi,%r14,8), %xmm4
    vmovsd  (%rdi,%r15,8), %xmm5

    # Pack into vector
    vunpcklpd %xmm3, %xmm2, %xmm6
    vunpcklpd %xmm5, %xmm4, %xmm7
    vinsertf128 $1, %xmm7, %ymm6, %ymm6

    # Load 4 val values
    vmovupd (%rsi,%rdx,8), %ymm7

    # Multiply and accumulate
    vmulpd  %ymm7, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    # Reduce vector to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Update pointers
    addq    $4, %rdx
    decq    %rbx
    jne     .Lvector_loop

.Lscalar_loop:
    # Process remaining elements (< 4)
    cmpq    %rax, %rdx
    jge     .Lstore_sum

.Lscalar_iter:
    movq    (%rcx,%rdx,8), %r12        # col[k]
    movsd   (%rdi,%r12,8), %xmm1       # x[col[k]]
    movsd   (%rsi,%rdx,8), %xmm2       # val[k]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .Lscalar_iter

.Lstore_sum:
    # Store y[i] = sum
    movsd   %xmm0, (%r10,%r8,8)

    # Restore loop variables
    movq    %r14, %r14                  # keep nrows
    movq    %r15, %r15                  # keep ncols
    movq    %rbx, %rbx                  # keep rowptr (avoid modifying)
    movq    %r12, %r12                  # keep col
    movq    %r13, %r13                  # keep val
    movq    %r11, %r11                  # keep x
    movq    40(%rsp), %r10              # keep y

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size spmv, .-spmv
