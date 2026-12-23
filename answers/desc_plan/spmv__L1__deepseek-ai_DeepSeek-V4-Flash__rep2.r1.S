    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r11           # r11 = nrows
    movq %rdx, %r13           # r13 = rowptr
    movq %rcx, %r14           # r14 = col
    movq %r8, %r15            # r15 = val
    movq %r9, %rbx            # rbx = x
    movq 8(%rsp), %r12        # r12 = y (after 6 pushes)

    # Outer loop: for (i=0; i<nrows; i++)
    xorl %ebp, %ebp           # i = 0
    testq %r11, %r11
    jz .Lend_outer            # if nrows == 0, skip

.Louter_loop:
    # Compute row_start = rowptr[i], row_end = rowptr[i+1]
    movq (%r13,%rbp,8), %rsi   # rsi = row_start
    movq 8(%r13,%rbp,8), %rdi  # rdi = row_end

    # If nnz == 0, set y[i] = 0.0 and continue
    cmpq %rdi, %rsi
    je .Lempty_row

    # Initialize vector accumulator to 0
    vpxor %ymm0, %ymm0, %ymm0

    # Inner loop: process 4 nonzeros at a time using AVX2 gather
    movq %rsi, %rax           # k = row_start
    leaq -4(%rdi), %rcx       # limit = row_end - 4
    cmpq %rcx, %rax
    jg .Lremainder_check      # if k > row_end-4, skip vector loop

.Lvector_loop:
    # Load 4 column indices into ymm1 (as integers)
    vmovdqu (%r14,%rax,8), %ymm1

    # Set mask to all ones for gather (AVX2 requires mask register)
    vpcmpeqd %ymm5, %ymm5, %ymm5   # all ones mask

    # Gather: load x[col[k]] for 4 indices => ymm2
    vpgatherqq %ymm5, (%rbx,%ymm1,8), %ymm2

    # Load 4 values from val[k] into ymm3
    vmovupd (%r15,%rax,8), %ymm3

    # Multiply val * x and add to accumulator
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    # Advance k by 4
    addq $4, %rax
    cmpq %rcx, %rax
    jle .Lvector_loop

.Lremainder_check:
    # Handle remaining 0-3 nonzeros
    cmpq %rdi, %rax
    jge .Lrow_done

    # Scalar handling for remainder; use xmm0 as scalar accumulator
    # Move the vector accumulator's low lane to xmm0 for scalar adds
    vextractf128 $0, %ymm0, %xmm0

.Lscalar_loop:
    # Load column index
    movq (%r14,%rax,8), %rcx    # rcx = col[k]
    # Load val[k]
    movsd (%r15,%rax,8), %xmm1
    # Load x[col[k]]
    movsd (%rbx,%rcx,8), %xmm2
    # Multiply and add to scalar accumulator
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # Advance
    incq %rax
    cmpq %rdi, %rax
    jl .Lscalar_loop

    # Combine scalar remainder into full 4-lane accumulator
    vmovddup %xmm0, %xmm1        # duplicate low double
    vpermilpd $0x1, %xmm0, %xmm2 # move second double
    vaddpd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # sum low two
    # Add this to the upper lanes of ymm0 if needed
    # For simplicity, use scalar reduction including all lanes
    vextractf128 $0, %ymm0, %xmm3
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vpermilpd $0x1, %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    # xmm3 now has full reduction of vector part, add scalar remainder
    vaddsd %xmm0, %xmm3, %xmm0
    jmp .Lstore

.Lrow_done:
    # Horizontal reduction of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $0x1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lstore:
    vzeroupper
    movsd %xmm0, (%r12,%rbp,8)   # y[i] = sum
    jmp .Lnext_row

.Lempty_row:
    movq $0, (%r12,%rbp,8)   # y[i] = 0.0

.Lnext_row:
    incq %rbp
    cmpq %r11, %rbp
    jl .Louter_loop

.Lend_outer:
    # Epilogue: restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spmv, .-spmv
