    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Argument registers (System V AMD64):
    # rdi = ni (long)
    # rsi = nj (long)
    # rdx = nk (long)
    # rcx = nl (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # r8  = tmp (double*)
    # r9  = A (const double*)
    # [rsp+8]  = B (const double*)
    # [rsp+16] = C (const double*)
    # [rsp+24] = D (double*)
    
    # Save callee-saved registers and set up stack frame
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp  # extra stack space, align to 32 bytes

    # Load args from stack
    # At function entry: rsp points to return address, rsp+8 to first stack arg (B)
    # After 6 pushes: rsp = original_rsp - 48
    # Then sub rsp, 32: rsp = original_rsp - 80
    # B was at original_rsp + 8, so relative to current rsp: 8 + 80 = 88
    # C was at original_rsp + 16, so: 16 + 80 = 96
    # D was at original_rsp + 24, so: 24 + 80 = 104
    
    movq 88(%rsp), %r12   # B
    movq 96(%rsp), %r13   # C
    movq 104(%rsp), %r14  # D

    # Save alpha and beta to memory for later use
    movq %xmm0, 0(%rsp)       # alpha
    movq %xmm1, 8(%rsp)   # beta

    # Set up loop variables
    # ni = %rdi
    # nj = %rsi
    # nk = %rdx
    # nl = %rcx
    
    # tmp pointer = %r8
    # A pointer = %r9

    # We'll compute tmp = alpha * A * B first
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    
    # For each i from 0 to ni-1
    xorl %r10d, %r10d  # i = 0
.Louter_i:
    cmpq %rdi, %r10
    jae .Ldone_outer_i
    
    # For each j from 0 to nj-1
    xorl %r11d, %r11d  # j = 0
    
.Louter_j:
    cmpq %rsi, %r11
    jae .Lnext_i
    
    # Compute sum_k A[i][k] * B[k][j]
    # A[i][k] = A + i*nk + k (in double units, so multiply by 8 for byte offset)
    # B[k][j] = B + k*nj + j
    
    # Load alpha
    movsd 0(%rsp), %xmm0
    
    # Initialize accumulator
    xorps %xmm1, %xmm1  # sum = 0
    
    xorl %r15d, %r15d     # k = 0
.Linner_k:
    cmpq %rdx, %r15
    jae .Lend_k
    
    # A[i][k] = A + (i*nk + k) * 8
    movq %r10, %rbx
    imulq %rdx, %rbx
    addq %r15, %rbx
    movsd (%r9,%rbx,8), %xmm2
    
    # B[k][j] = B + (k*nj + j) * 8
    movq %r15, %rbx
    imulq %rsi, %rbx
    addq %r11, %rbx
    movsd (%r12,%rbx,8), %xmm3
    
    # Multiply and add to sum
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r15
    jmp .Linner_k
.Lend_k:
    
    # Multiply sum by alpha
    mulsd %xmm0, %xmm1
    
    # Store to tmp[i][j]
    # tmp[i][j] = tmp + (i*nj + j) * 8
    movq %r10, %rbx
    imulq %rsi, %rbx
    addq %r11, %rbx
    movsd %xmm1, (%r8,%rbx,8)
    
    incq %r11
    jmp .Louter_j
.Lnext_i:
    incq %r10
    jmp .Louter_i
.Ldone_outer_i:
    
    # Now compute D = beta * D + tmp * C
    # D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    
    # For each i from 0 to ni-1
    xorl %r10d, %r10d  # i = 0
.Louter_i2:
    cmpq %rdi, %r10
    jae .Ldone_outer_i2
    
    # For each j from 0 to nl-1
    xorl %r11d, %r11d  # j = 0
.Louter_j2:
    cmpq %rcx, %r11
    jae .Lnext_i2
    
    # Load beta
    movsd 8(%rsp), %xmm0
    
    # Load current D[i][j]
    # D[i][j] = D + (i*nl + j) * 8
    movq %r10, %rbx
    imulq %rcx, %rbx
    addq %r11, %rbx
    movsd (%r14,%rbx,8), %xmm1
    
    # Multiply by beta
    mulsd %xmm0, %xmm1
    
    # Compute sum_k tmp[i][k] * C[k][j]
    xorps %xmm2, %xmm2  # sum = 0
    xorl %r15d, %r15d     # k = 0
.Linner_k2:
    cmpq %rsi, %r15
    jae .Lend_k2
    
    # tmp[i][k] = tmp + (i*nj + k) * 8
    movq %r10, %rbx
    imulq %rsi, %rbx
    addq %r15, %rbx
    movsd (%r8,%rbx,8), %xmm3
    
    # C[k][j] = C + (k*nl + j) * 8
    movq %r15, %rbx
    imulq %rcx, %rbx
    addq %r11, %rbx
    movsd (%r13,%rbx,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r15
    jmp .Linner_k2
.Lend_k2:
    
    # Add sum to beta*D[i][j]
    addsd %xmm2, %xmm1
    
    # Store back to D[i][j]
    movq %r10, %rbx
    imulq %rcx, %rbx
    addq %r11, %rbx
    movsd %xmm1, (%r14,%rbx,8)
    
    incq %r11
    jmp .Louter_j2
.Lnext_i2:
    incq %r10
    jmp .Louter_i2
.Ldone_outer_i2:
    
    # Epilogue
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
