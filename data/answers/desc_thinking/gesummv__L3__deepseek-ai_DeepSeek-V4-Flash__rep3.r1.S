    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V calling convention:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp
    # r8 = x, r9 = y
    
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Save parameters
    mov     %rdi, %r10          # n
    mov     %rsi, %r11          # A
    mov     %rdx, %r12          # B
    mov     %rcx, %r13          # tmp
    mov     %r8,  %r14          # x
    mov     %r9,  %r15          # y
    
    # Save alpha and beta in xmm8, xmm9
    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta
    
    # Process row by row
    xor     %r8, %r8            # i = 0
row_loop:
    cmp     %r10, %r8
    jge     done
    
    # Compute sum for this row: acc = sum_j(A[i,j]*x[j])
    vxorpd  %ymm0, %ymm0, %ymm0  # acc = 0
    xor     %r9, %r9            # j = 0
col_loop:
    cmp     %r10, %r9
    jge     col_done
    
    # Compute index: (i*n + j) * 8
    mov     %r8, %rbx
    imul    %r10, %rbx          # i*n
    add     %r9, %rbx           # i*n + j
    shl     $3, %rbx            # *8 for double
    
    # Load x[j]
    vmovsd  (%r14,%r9,8), %xmm2
    
    # A[i*n+j] * x[j] and accumulate
    vmovsd  (%r11,%rbx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    inc     %r9
    jmp     col_loop
col_done:
    # tmp[i] = alpha * acc_alpha
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r8,8)
    
    # Now compute for B: acc = sum_j(B[i,j]*x[j])
    vxorpd  %ymm0, %ymm0, %ymm0  # acc = 0
    xor     %r9, %r9            # j = 0
col_loop_b:
    cmp     %r10, %r9
    jge     col_done_b
    
    # Compute index: (i*n + j) * 8
    mov     %r8, %rbx
    imul    %r10, %rbx          # i*n
    add     %r9, %rbx           # i*n + j
    shl     $3, %rbx            # *8 for double
    
    # Load x[j]
    vmovsd  (%r14,%r9,8), %xmm2
    
    # B[i*n+j] * x[j] and accumulate
    vmovsd  (%r12,%rbx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    inc     %r9
    jmp     col_loop_b
col_done_b:
    # y[i] = tmp[i] + beta * acc_beta
    vmulsd  %xmm9, %xmm0, %xmm0
    vaddsd  (%r13,%r8,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r8,8)
    
    inc     %r8
    jmp     row_loop
    
done:
    # Restore registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gesummv, .-gesummv
