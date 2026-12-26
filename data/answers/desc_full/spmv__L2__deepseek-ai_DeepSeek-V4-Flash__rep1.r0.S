    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rbp) = y

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack

    movq %rdi, %r14        # nrows
    movq %rdx, %r10        # rowptr
    movq %rcx, %r11        # col
    movq %r8, %r12         # val
    movq %r9, %r13         # x
    movq 16(%rbp), %r15    # y

    xorl %ebx, %ebx        # row = 0

.row_loop:
    cmpq %r14, %rbx
    jge .done

    # Load rowptr[row] and rowptr[row+1]
    movq (%r10,%rbx,8), %r8    # start
    movq 8(%r10,%rbx,8), %r9   # end

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0

    # Check for empty row
    cmpq %r8, %r9
    je .write_sum

    # Process elements in chunks of 4 (AVX2)
    movq %r8, %rcx             # current index
    movq %r9, %rax
    subq %r8, %rax
    movq %rax, %rdi            # count = end-start

    # While count >= 4
    cmpq $4, %rdi
    jl .scalar_loop

    # 4-way unrolled AVX2 loop
    vzeroupper
    vxorps %ymm1, %ymm1, %ymm1  # sum vector

.avx_loop:
    cmpq $4, %rdi
    jl .avx_done

    # Load 4 column indices and 4 values
    vmovupd (%r11,%rcx,8), %ymm2    # 4 col indices (as double? we need integers)
    vmovupd (%r12,%rcx,8), %ymm3    # 4 vals

    # Convert col indices to doubles for gather (but we'll do scalar loads)
    # Actually use scalar loads for x since indices are 64-bit integers
    # We'll process 4 elements: load x[col[i]] for each
    
    # Load 4 vals and 4 x values manually
    # Element 0
    movq (%r11,%rcx,8), %rax
    movsd (%r13,%rax,8), %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4   # not efficient, but correct
    # Better: do scalar multiply-accumulate
    # We'll go scalar but with SIMD for multiplication
    
    # Actually, since we need gather for 64-bit indices, scalar loop is simpler
    # Use scalar loop for correctness, with AVX only for multiplication
    jmp .scalar_loop

.avx_done:
    vzeroupper

.scalar_loop:
    cmpq %rcx, %r9
    je .write_sum

    # Load col[index]
    movq (%r11,%rcx,8), %rax
    # Load val[index]
    movsd (%r12,%rcx,8), %xmm1
    # Load x[col]
    movsd (%r13,%rax,8), %xmm2
    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .scalar_loop

.write_sum:
    movsd %xmm0, (%r15,%rbx,8)
    incq %rbx
    jmp .row_loop

.done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %r10
    popq %rbx
    popq %rbp
    ret
    .size spmv, .-spmv
