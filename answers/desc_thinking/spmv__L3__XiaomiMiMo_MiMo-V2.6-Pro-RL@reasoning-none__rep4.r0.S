    .text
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

    # Map arguments to registers
    movq    %rdi, %r12      # r12 = nrows
    movq    %rsi, %r13      # r13 = ncols
    movq    %rdx, %r14      # r14 = rowptr
    # %rcx = col
    # %r8  = val
    movq    %r9, %r15       # r15 = x

    movq    56(%rsp), %rbp  # rbp = y (Stack argument located at 56(%rsp) after 6 pushes)
    xorq    %rbx, %rbx      # i = 0 (Row index)

.Lloop_rows:
    cmpq    %r12, %rbx
    jge     .Lend

    # Load row range
    movq    (%r14, %rbx, 8), %rax  # start_idx = rowptr[i]
    movq    8(%r14, %rbx, 8), %rdx # end_idx = rowptr[i+1]
    
    cmpq    %rdx, %rax
    jge     .Lrow_done      # If empty row, result is 0.

    # Prepare loop pointers
    # val_ptr = val + start_idx * 8
    leaq    (%r8, %rax, 8), %r10
    # col_ptr = col + start_idx * 8
    leaq    (%rcx, %rax, 8), %rsi
    
    # Calculate count = end_idx - start_idx
    subq    %rax, %rdx

    # Initialize accumulator to 0.0 (using integer zero for speed)
    movq    $0, %r11

    cmpq    $4, %rdx
    jl      .Lup_scalar

    # Align pointers to 32 bytes for AVX efficiency
    testq   $31, %r10
    jz      .Luv_loop_avx

    # Process single element to advance status/misalignment
    movq    (%rsi), %rax
    movsd   (%r10), %xmm1
    mulsd   (%r15, %rax, 8), %xmm1
    addsd   %xmm1, %r11
    addq    $8, %r10
    addq    $8, %rsi
    decq    %rdx
    cmpq    $4, %rdx
    jl      .Lup_scalar

    # Alignment Check 2
    testq   $31, %r10
    jz      .Luv_loop_avx

    # Process single element 2
    movq    (%rsi), %rax
    movsd   (%r10), %xmm1
    mulsd   (%r15, %rax, 8), %xmm1
    addsd   %xmm1, %r11
    addq    $8, %r10
    addq    $8, %rsi
    decq    %rdx
    cmpq    $4, %rdx
    jl      .Lup_scalar

    # Alignment Check 3
    testq   $31, %r10
    jz      .Luv_loop_avx

    # Process single element 3
    movq    (%rsi), %rax
    movsd   (%r10), %xmm1
    mulsd   (%r15, %rax, 8), %xmm1
    addsd   %xmm1, %r11
    addq    $8, %r10
    addq    $8, %rsi
    decq    %rdx
    cmpq    $4, %rdx
    jl      .Lup_scalar

.Luv_loop_avx:
    # AVX Main Loop: Process 4 elements
    vmovupd (%r10), %ymm0       # load val[0..3]
    vmovupd (%rsi), %ymm1       # load col[0..3]
    
    # Gather x[col[0..3]]
    vgatherqpd %ymm2, (%r15, %ymm1, 8), %ymm3
    
    vmulpd  %ymm2, %ymm0, %ymm2 # v * x[col]
    vhaddpd %ymm2, %ymm2, %ymm6 # sum pairs
    vextractf128 $1, %ymm6, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6 # sum halves
    vaddsd  %xmm6, %r11, %r11   # add to accumulator

    addq    $32, %r10
    addq    $32, %rsi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jge     .Luv_loop_avx

.Lup_scalar:
    # Scalar Loop: Process remainder
    vzeroupper                  # Required cleanup after AVX
    testq   %rdx, %rdx
    jz      .Lrow_done

.Ls_loop:
    movq    (%rsi), %rax        # c = *col_ptr
    movsd   (%r10), %xmm1       # v = *val_ptr
    mulsd   (%r15, %rax, 8), %xmm1 # v * x[c]
    addsd   %xmm1, %r11         # acc += v
    addq    $8, %r10
    addq    $8, %rsi
    decq    %rdx
    jnz     .Ls_loop

.Lrow_done:
    # Store result
    movsd   %r11, (%rbp, %rbx, 8)
    
    incq    %rbx
    jmp     .Lloop_rows

.Lend:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
