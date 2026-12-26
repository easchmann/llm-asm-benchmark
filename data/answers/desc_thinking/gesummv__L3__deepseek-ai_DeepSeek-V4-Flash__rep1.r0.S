    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Prologue: push rbp and set up stack frame
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments (System V):
    # rdi = n, rsi = alpha, rdx = beta, rcx = A
    # r8 = B, r9 = tmp, stack +16 = x, stack +24 = y
    
    # Load n into r10d
    movl    %edi, %r10d
    
    # Compute offsets and sizes
    # n in r10d
    # We'll use r11 as offset for row*8 bytes
    # r12d = j counter
    # r13d = i counter
    
    xchgq   %rcx, %rsi       # Now rsi = A, rcx = alpha (as bits)
    # Wait, let's fix that: We need to be careful with the calling convention.
    # Actually rsi holds double alpha in bits (in low 64 bits of rsi)
    # rdx holds double beta
    # rcx = A pointer
    # We already have them. Let's just move things around properly.
    
    # Preserve alpha and beta in xmm registers
    movq    %rsi, %xmm8       # alpha bits
    movq    %rdx, %xmm9       # beta bits
    
    # Swap A and B correctly:
    # rcx = A, r8 = B, r9 = tmp
    # Stack: 16(%rbp) = x, 24(%rbp) = y
    
    # Compute n*n elements in the matrices (but we'll loop with n)
    
    # Loop structure:
    # for (i = 0; i < n; i++)
    #   tmp[i] = 0
    #   for (j = 0; j < n; j++)
    #       tmp[i] += A[i*n+j] * x[j]
    #   tmp[i] *= alpha
    #   for (j = 0; j < n; j++)
    #       y[i] += B[i*n+j] * x[j]
    #   y[i] *= beta
    #   y[i] += tmp[i]
    
    # Actually we can combine: first compute tmp, then combine with B*x
    
    movl    %r10d, %ecx
    imull   %r10d, %ecx       # ecx = n*n (not needed directly for loops)
    
    # Initialize tmp array to zero
    movl    $0, %r11d         # i = 0
.Linit_loop:
    cmpl    %r10d, %r11d
    jge     .Linit_done
    movq    $0, (%r9,%r11,8)   # tmp[i] = 0.0
    incq    %r11
    jmp     .Linit_loop
.Linit_done:
    
    # Compute tmp = A * x
    movl    $0, %r13d          # i = 0
.Louter_loop:
    cmpl    %r10d, %r13d
    jge     .Louter_done
    
    # Compute row offset for i: (i*n)*8
    movl    %r13d, %eax
    imull   %r10d, %eax        # eax = i*n (as int)
    shlq    $3, %rax           # multiply by 8 (bytes per double)
    movq    %rax, %r14          # r14 = offset for row i in A and B
    
    # Compute sum for tmp[i]
    xorpd   %xmm0, %xmm0      # sum = 0.0
    movl    $0, %r12d          # j = 0
.Linner_loop_tmp:
    cmpl    %r10d, %r12d
    jge     .Lin_done_tmp
    # load A[i*n+j]
    movq    %r14, %rax
    movl    %r12d, %ecx
    shlq    $3, %rcx          # j*8
    addq    %rcx, %rax        # offset for A[i*n+j]
    movq    (%rsi,%rax), %xmm1   # A[i*n+j]
    # load x[j]
    movq    16(%rbp), %rdx    # x pointer (saved from stack)
    movq    (%rdx,%r12,8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1      # A[i][j] * x[j]
    addsd   %xmm1, %xmm0      # sum += ...
    incq    %r12
    jmp     .Linner_loop_tmp
.Lin_done_tmp:
    # Store tmp[i] = sum * alpha
    mulsd   %xmm8, %xmm0
    movq    %xmm0, (%r9,%r13,8)
    
    incq    %r13
    jmp     .Louter_loop
.Louter_done:
    
    # Now compute y = beta*B*x + tmp (which already has alpha*A*x)
    movl    $0, %r13d          # i = 0
.Louter2_loop:
    cmpl    %r10d, %r13d
    jge     .Louter2_done
    
    # Compute row offset for i
    movl    %r13d, %eax
    imull   %r10d, %eax
    shlq    $3, %rax
    movq    %rax, %r14          # offset for row i
    
    # Compute beta*B*x sum
    xorpd   %xmm0, %xmm0
    movl    $0, %r12d          # j = 0
.Linner_loop_B:
    cmpl    %r10d, %r12d
    jge     .Lin_done_B
    # load B[i*n+j]
    movq    %r14, %rax
    movl    %r12d, %ecx
    shlq    $3, %rcx
    addq    %rcx, %rax
    movq    (%r8,%rax), %xmm1   # B[i][j]
    movq    16(%rbp), %rdx
    movq    (%rdx,%r12,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r12
    jmp     .Linner_loop_B
.Lin_done_B:
    # y[i] = tmp[i] + beta * (B*x)_i
    mulsd   %xmm9, %xmm0       # beta * sum
    addsd   (%r9,%r13,8), %xmm0  # + tmp[i]
    
    # Store y[i]
    movq    24(%rbp), %rdx     # y pointer
    movq    %xmm0, (%rdx,%r13,8)
    
    incq    %r13
    jmp     .Louter2_loop
.Louter2_done:
    
    # Epilogue: restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gesummv, .-gesummv
