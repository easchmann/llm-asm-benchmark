    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V calling convention:
    # rdi = n, rsi = alpha, rdx = beta
    # rcx = A, r8 = B, r9 = tmp
    # stack: x at 8(%rsp), y at 16(%rsp)
    
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp
    
    # Save parameters
    mov     %rdi, %r10          # n
    mov     %rsi, %r11          # alpha
    mov     %rdx, %r12          # beta
    mov     %rcx, %r13          # A
    mov     %r8,  %r14          # B
    mov     %r9,  %r15          # tmp
    
    mov     16(%rbp), %rax      # x
    mov     24(%rbp), %rdx      # y
    
    # Convert alpha and beta to AVX double
    vmovsd  %xmm0, %xmm0, %xmm6 # alpha
    vmovsd  %xmm1, %xmm1, %xmm7 # beta
    
    # Zero fill y
    xor     %r8, %r8
    mov     %r10, %rcx          # n
    vxorpd  %ymm0, %ymm0, %ymm0
zero_loop:
    vmovupd %ymm0, (%rdx,%r8,8)
    add     $4, %r8
    cmp     %r10, %r8
    jl      zero_loop
    
    # Handle remainder of y (if n not multiple of 4)
    mov     %r10, %r8
    and     $-4, %r8
    cmp     %r8, %r10
    je      init_done
    # Zero remainder elements
    mov     %r10, %r9
    sub     %r8, %r9
    xor     %r8, %r8
rem_zero:
    movsd   %xmm0, (%rdx,%r8,8)
    inc     %r8
    inc     %r9
    cmp     %r10, %r8
    jl      rem_zero
    
init_done:
    # Outer loop over rows i = 0 to n-1
    xor     %r8, %r8            # i = 0
row_loop:
    cmp     %r10, %r8
    jge     done
    
    # Compute sum for this row
    vxorpd  %ymm0, %ymm0, %ymm0  # acc_alpha = 0
    vxorpd  %ymm1, %ymm1, %ymm1  # acc_beta = 0
    xor     %r9, %r9            # j = 0
col_loop:
    cmp     %r10, %r9
    jge     col_done
    
    # Compute indices
    mov     %r8, %r11
    imul    %r10, %r11          # i*n
    add     %r9, %r11           # i*n + j
    shl     $3, %r11            # *8 for double
    
    # Load x[j]
    mov     16(%rbp), %rax
    vmovsd  (%rax,%r9,8), %xmm2
    
    # Load A[i*n+j]
    vmovsd  (%r13,%r11), %xmm3
    # Multiply A[i*n+j] * x[j] and add
    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    # Load B[i*n+j]
    vmovsd  (%r14,%r11), %xmm3
    # Multiply B[i*n+j] * x[j] and add
    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    
    inc     %r9
    jmp     col_loop
col_done:
    # tmp[i] = alpha * acc_alpha + beta * acc_beta
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r8,8)
    
    inc     %r8
    jmp     row_loop
    
done:
    # Restore registers
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gesummv, .-gesummv
