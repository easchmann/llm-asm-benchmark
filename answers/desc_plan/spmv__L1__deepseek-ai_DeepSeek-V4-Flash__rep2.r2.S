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
    movq %rsi, %r10           # r10 = ncols (not used, but preserved)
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

    # Note: gather may leave some lanes zero if the mask was overwritten; 
    # we must reset mask for the next iteration
    vpcmpeqd %ymm5, %ymm5, %ymm5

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

    # Scalar handling for remainder; use scalar accumulator xmm6
    # First, extract low 128-bit from ymm0 and reduce it
    vextractf128 $0, %ymm0, %xmm6
    vpermilpd $0x1, %xmm6, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6   # xmm6 = low half sum (low two doubles)
    vextractf128 $1, %ymm0, %xmm7
    vpermilpd $0x1, %xmm7, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7   # xmm7 = high half sum
    vaddsd %xmm7, %xmm6, %xmm6   # xmm6 = full reduction of ymm0

    # Now handle remaining 0-3 elements with scalar
    movq %rax, %rcx            # rcx = k

.Lscalar_loop:
    # Load column index
    movq (%r14,%rcx,8), %rdx   # rdx = col[k]
    # Load val[k]
    movsd (%r15,%rcx,8), %xmm1
    # Load x[col[k]]
    movsd (%rbx,%rdx,8), %xmm2
    # Multiply and add to scalar accumulator
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm6, %xmm6
    # Advance
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lscalar_loop

    # Store the result
    movsd %xmm6, (%r12,%rbp,8)   # y[i] = sum
    jmp .Lnext_row

.Lrow_done:
    # Horizontal reduction of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $0x1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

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
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spmv, .-spmv
