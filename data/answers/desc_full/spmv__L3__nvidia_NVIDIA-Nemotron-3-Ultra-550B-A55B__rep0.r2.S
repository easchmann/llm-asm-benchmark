.text
.globl spmv
.type spmv, @function
spmv:
    # Load 7th argument (y) from stack (8(%rsp) before any pushes)
    movq    8(%rsp), %r15

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move register arguments to callee-saved registers for the duration
    movq    %rcx, %r12        # col
    movq    %r8, %r13         # val
    movq    %r9, %r14         # x
    # %rdi = nrows
    # %rdx = rowptr
    # %rsi = ncols (unused)
    # %r15 = y

    # Prepare a mask register (all 1s) for vgatherqpd (XMM version)
    vpcmpeqq %xmm2, %xmm2, %xmm2

    xorq    %r11, %r11        # row index i = 0

.Louter_loop:
    cmpq    %rdi, %r11
    jge     .Louter_end

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %r11, 8), %rax       # start = rowptr[i]
    movq    8(%rdx, %r11, 8), %rcx      # end = rowptr[i+1]
    subq    %rax, %rcx                  # rcx = count (end - start)
    jz      .Lzero_row

    # Initialize scalar accumulator (low 64 bits of xmm3)
    vxorpd  %xmm3, %xmm3, %xmm3

    # Vectorized inner loop: process 2 elements per iteration using 128-bit gather
.Lvec_loop:
    cmpq    $2, %rcx
    jl      .Lscalar_loop

    # Set mask to all 1s (vgatherqpd modifies the mask register)
    vpcmpeqq %xmm2, %xmm2, %xmm2
    # Load 2 column indices (64-bit each) into xmm1
    vmovupd (%r12, %rax, 8), %xmm1
    # Gather 2 x values using mask in xmm2, result in xmm0
    vgatherqpd (%r14, %xmm1, 8), %xmm2, %xmm0
    # Load 2 matrix values
    vmovupd (%r13, %rax, 8), %xmm4
    # Multiply
    vmulpd  %xmm4, %xmm0, %xmm0
    # Horizontal sum of 2 doubles in xmm0 -> low 64 bits of xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Accumulate into scalar sum (xmm3)
    vaddsd  %xmm0, %xmm3, %xmm3

    addq    $2, %rax
    subq    $2, %rcx
    jmp     .Lvec_loop

# Scalar cleanup for remaining 0-1 elements
.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Lstore_result

    movq    (%r12, %rax, 8), %rbx       # col[index]
    movsd   (%r13, %rax, 8), %xmm0      # val[index]
    mulsd   (%r14, %rbx, 8), %xmm0      # val * x[col]
    vaddsd  %xmm0, %xmm3, %xmm3         # accumulate

    addq    $1, %rax
    subq    $1, %rcx
    jmp     .Lscalar_loop

.Lstore_result:
    vmovsd  %xmm3, (%r15, %r11, 8)      # y[i] = sum
    jmp     .Lnext_row

.Lzero_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15, %r11, 8)      # y[i] = 0

.Lnext_row:
    incq    %r11
    jmp     .Louter_loop

.Louter_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
