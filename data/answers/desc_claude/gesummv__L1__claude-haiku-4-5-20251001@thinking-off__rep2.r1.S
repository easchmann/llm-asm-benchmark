.globl gesummv

.text
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    # Handle n <= 0
    test    %rdi, %rdi
    jle     .Lend
    
    # Save non-volatile registers if needed
    push    %rbx
    push    %r12
    
    xor     %r10, %r10        # i = 0
    
.Lrow_loop:
    cmp     %r10, %rdi
    jge     .Ldone
    
    # Initialize tmp[i] = 0 and y[i] = 0
    xorpd   %xmm2, %xmm2      # sum_a = 0 (for tmp[i])
    xorpd   %xmm3, %xmm3      # sum_b = 0 (for y[i] before scaling)
    
    xor     %r11, %r11        # j = 0
    
.Linner_loop:
    cmp     %r11, %rdi
    jge     .Linner_done
    
    # Load x[j]
    movsd   (%r8,%r11,8), %xmm4
    
    # Compute offset: i*n + j
    mov     %r10, %rax
    imul    %rdi, %rax
    add     %r11, %rax
    
    # Load A[i][j] and B[i][j]
    movsd   (%rsi,%rax,8), %xmm5      # A[i][j]
    movsd   (%rdx,%rax,8), %xmm6      # B[i][j]
    
    # Multiply and accumulate
    mulsd   %xmm4, %xmm5              # A[i][j] * x[j]
    mulsd   %xmm4, %xmm6              # B[i][j] * x[j]
    
    addsd   %xmm5, %xmm2              # sum_a += A[i][j] * x[j]
    addsd   %xmm6, %xmm3              # sum_b += B[i][j] * x[j]
    
    inc     %r11
    jmp     .Linner_loop
    
.Linner_done:
    # Store tmp[i] = sum_a
    movsd   %xmm2, (%rcx,%r10,8)
    
    # Store y[i] = sum_b (step 2)
    movsd   %xmm3, (%r9,%r10,8)
    
    # Now compute y[i] = alpha * tmp[i] + beta * y[i]
    # tmp[i] is in xmm2, y[i] (sum_b) is in xmm3
    movsd   %xmm2, %xmm7
    mulsd   %xmm0, %xmm7              # alpha * tmp[i]
    
    movsd   %xmm3, %xmm8
    mulsd   %xmm1, %xmm8              # beta * y[i]
    
    addsd   %xmm8, %xmm7              # alpha * tmp[i] + beta * y[i]
    
    # Store final y[i]
    movsd   %xmm7, (%r9,%r10,8)
    
    inc     %r10
    jmp     .Lrow_loop
    
.Ldone:
    pop     %r12
    pop     %rbx
    
.Lend:
    ret
