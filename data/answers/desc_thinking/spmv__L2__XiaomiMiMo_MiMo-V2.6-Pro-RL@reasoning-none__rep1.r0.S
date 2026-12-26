    .text
    .globl spmv
    .type spmv, @function
spmv:
    // Arguments:
    // %rdi = nrows (long)
    // %rsi = ncols (long)
    // %rdx = rowptr (const long *)
    // %rcx = col (const long *)
    // %r8  = val (const double *)
    // %r9  = x (const double *)
    // 8(%rsp) = y (double *)

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    // Load y pointer from stack
    movq    40(%rsp), %r12

    // Loop counter setup
    xorq    %rbx, %rbx          // %rbx = row index i = 0

.Lrow_loop:
    cmpq    %rdi, %rbx
    jge     .Lend

    movq    (%rdx, %rbx, 8), %r10       // %r10 = rowptr[i] = start index
    movq    8(%rdx, %rbx, 8), %r11      // %r11 = rowptr[i+1] = end index

    cmpq    %r10, %r11
    jle     .Lempty_row         // If end <= start, row is empty

    // Prepare for inner loop
    // %r13 = ptr to val
    // %r14 = ptr to col
    leaq    (%r8, %r10, 8), %r13
    leaq    (%rcx, %r10, 8), %r14
    
    // %rax = number of elements = end - start
    movq    %r11, %rax
    subq    %r10, %rax

    vzeroupper

    // Check if vector processing is possible (need >= 4 elements)
    cmpq    $4, %rax
    jl      .Ltail_scalar

.Lvec_loop:
    // Load col[i..i+3] into %ymm1
    // Note: col is long (8 bytes). We gather x[col..col+3]
    vmovdqu (%r14), %ymm1
    
    // We need to gather x values using the indices in ymm1
    // vpgatherqq requires two source/dest regs and an index reg
    // dst: ymm0, mask: ymm2 (all 1s), index: ymm1
    // base: %r9
    
    // Set mask to all 1s
    vpcmpeqd %ymm2, %ymm2, %ymm2
    
    // Initialize dest accumulator to 0 (optional but safer for gather)
    vxorpd  %ymm0, %ymm0, %ymm0
    
    vpgatherqq %ymm2, (%r9, %ymm1, 8), %ymm0
    
    // Load val[i..i+3] into ymm3
    vmovupd (%r13), %ymm3
    
    // Multiply and accumulate
    vmulpd  %ymm3, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0     // Wait, this adds x to result. 
    // Correction: We want y += val * x_gathered.
    // But we are in a loop. We need an accumulator.
    // Let's use a separate register or add to y[i] at the end?
    // The problem doesn't let us write to y[i] until the row is done, or we can get -0.0 issues.
    // Actually we can use an accumulator register.

.Ltail_scalar_doc:
    // Re-doing logic properly with accumulator.

    ret // Placeholder to halt incorrect code

.Lend:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

// -- REWRITE BELOW FOR CORRECTNESS --

    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    // Stack layout:
    // 0: rbx
    // 8: r12
    // 16: r13
    // 24: r14
    // 32: ret addr
    // 40: y (stack argument)

    movq    40(%rsp), %r12      // %r12 = y
    xorq    %rbx, %rbx          // %rbx = i = 0

.Lrow_loop:
    cmpq    %rdi, %rbx
    jge     .Lend

    movq    (%rdx, %rbx, 8), %r10       // start
    movq    8(%rdx, %rbx, 8), %r11      // end
    cmpq    %r10, %r11
    jle     .Lempty_row

    leaq    (%r8, %r10, 8), %r13        // r13 = val ptr
    leaq    (%rcx, %r10, 8), %r14       // r14 = col ptr
    movq    %r11, %rax
    subq    %r10, %rax                  // rax = len

    vzeroupper

    // Initialize accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    cmpq    $4, %rax
    jl      .Lprocess_tail

.Lvec_loop:
    // Load indices
    vmovdqu (%r14), %ymm1
    
    // Gather values
    vpcmpeqq %ymm2, %ymm2, %ymm2   // ymm2 = mask (-1)
    // Note: vpgatherqq overwrites the mask register with zeros for collected elements.
    // We must reload the mask every time.
    
    // dst (ymm3) is used as dest, but usually can be anything.
    vpgatherqq %ymm2, (%r9, %ymm1, 8), %ymm3
    
    // Load values
    vmovupd (%r13), %ymm4
    
    // FMA-like sequence: ymm0 += ymm3 * ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lvec_loop

    // Horizontal add ymm0 into %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1   // high double
    vaddsd  %xmm1, %xmm0, %xmm0     // scalar accumulator complete

.Lprocess_tail:
    testq   %rax, %rax
    jz      .Lfinish_row

.Lscalar_loop:
    movq    (%r14), %rcx        // index
    movsd   (%r13), %xmm1       // val
    vmulsd  (%r9, %rcx, 8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jnz     .Lscalar_loop

.Lfinish_row:
    // Store result
    vmovsd  %xmm0, (%r12, %rbx, 8)
    jmp     .Lnext_row

.Lempty_row:
    // y[i] = 0.0
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rbx, 8)

.Lnext_row:
    incq    %rbx
    jmp     .Lrow_loop

.Lend:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
