.text
.globl gesummv
.type gesummv, @function

gesummv:
    // rdi = n, xmm0 = alpha, xmm1 = beta
    // rcx = A, r8 = B, r9 = tmp
    // 8(%rsp) = x, 16(%rsp) = y (after return address)
    
    // Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    // Save parameters in callee-saved registers
    movq    %rdi, %r12          // n
    movq    %rcx, %r13          // A
    movq    %r8,  %r14          // B
    movq    %r9,  %r15          // tmp
    
    // Load x and y from stack
    movq    16(%rbp), %rbx      // x
    movq    24(%rbp), %rcx      // y
    
    // Save alpha and beta in registers we won't clobber
    movapd  %xmm0, %xmm14       // alpha
    movapd  %xmm1, %xmm15       // beta
    
    // === Compute tmp = A * x ===
    xorl    %r8d, %r8d          // i = 0 (r8 as loop counter)
    
.L_outer_tmp:
    cmpq    %r12, %r8           // if i >= n, done
    jge     .L_finish_tmp
    
    // Compute sum = 0
    xorpd   %xmm0, %xmm0        // sum in xmm0
    
    // Compute offset = i * n (use rax)
    movq    %r8, %rax
    imulq   %r12, %rax          // rax = i*n
    
    // Inner loop over j
    xorl    %r9d, %r9d          // j = 0 (r9 as inner loop counter)
    
.L_inner_tmp:
    cmpq    %r12, %r9           // if j >= n, done inner
    jge     .L_store_tmp
    
    // Load A[i*n+j]
    movq    %rax, %r10          // r10 = i*n
    addq    %r9, %r10           // r10 = i*n + j
    movq    (%r13,%r10,8), %xmm1 // A[i*n+j]
    
    // Load x[j]
    movq    (%rbx,%r9,8), %xmm2 // x[j]
    
    // sum += A[i*n+j] * x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r9
    jmp     .L_inner_tmp
    
.L_store_tmp:
    // tmp[i] = sum
    movq    %xmm0, (%r15,%r8,8)
    
    incq    %r8
    jmp     .L_outer_tmp
    
.L_finish_tmp:

    // === Compute y = alpha * A*x + beta * B*x ===
    // Use tmp for A*x, compute B*x on the fly
    xorl    %r8d, %r8d          // i = 0 (reuse r8)
    
.L_outer_y:
    cmpq    %r12, %r8           // if i >= n, done
    jge     .L_done_y
    
    // Compute sum = 0
    xorpd   %xmm0, %xmm0        // sum for B*x
    
    // Compute offset = i * n
    movq    %r8, %rax
    imulq   %r12, %rax          // rax = i*n
    
    // Inner loop over j
    xorl    %r9d, %r9d          // j = 0
    
.L_inner_y:
    cmpq    %r12, %r9           // if j >= n, done inner
    jge     .L_store_y
    
    // Load B[i*n+j]
    movq    %rax, %r10
    addq    %r9, %r10           // r10 = i*n + j
    movq    (%r14,%r10,8), %xmm1 // B[i*n+j]
    
    // Load x[j]
    movq    (%rbx,%r9,8), %xmm2 // x[j]
    
    // sum += B[i*n+j] * x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r9
    jmp     .L_inner_y
    
.L_store_y:
    // sum = beta * sum
    mulsd   %xmm15, %xmm0
    
    // Load tmp[i] (A*x[i]) and multiply by alpha
    movq    (%r15,%r8,8), %xmm1 // tmp[i]
    mulsd   %xmm14, %xmm1       // alpha * tmp[i]
    
    // y[i] = alpha * tmp[i] + beta * sum
    addsd   %xmm1, %xmm0
    movq    %xmm0, (%rcx,%r8,8)
    
    incq    %r8
    jmp     .L_outer_y
    
.L_done_y:

    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
