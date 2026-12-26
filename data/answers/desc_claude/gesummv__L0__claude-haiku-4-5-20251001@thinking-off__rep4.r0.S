.globl gesummv
.text
gesummv:
    # Arguments (System V calling convention):
    # rdi = n
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (pointer)
    # rdx = B (pointer)
    # rcx = tmp (pointer)
    # r8 = x (pointer)
    # r9 = y (pointer)
    
    # Check if n <= 0
    test    %rdi, %rdi
    jle     .L_done
    
    # Prepare for loop: i = 0
    xor     %r10, %r10              # r10 = i
    
.L_outer_loop:
    cmp     %r10, %rdi              # if (i >= n) break
    jle     .L_done
    
    # Initialize tmp[i] = 0.0 and y[i] = 0.0
    pxor    %xmm2, %xmm2            # xmm2 = 0.0 (for tmp[i])
    pxor    %xmm3, %xmm3            # xmm3 = 0.0 (for y[i])
    
    # j = 0
    xor     %r11, %r11              # r11 = j
    
.L_inner_loop:
    cmp     %r11, %rdi              # if (j >= n) break
    jle     .L_inner_done
    
    # Calculate A[i*n + j] offset: (i*n + j)*8
    mov     %r10, %rax              # rax = i
    imul    %rdi, %rax              # rax = i*n
    add     %r11, %rax              # rax = i*n + j
    shl     $3, %rax                # rax = (i*n + j)*8
    
    # Load A[i*n + j], x[j]
    movsd   (%rsi, %rax), %xmm4     # xmm4 = A[i*n + j]
    mov     %r11, %rax              # rax = j
    shl     $3, %rax                # rax = j*8
    movsd   (%r8, %rax), %xmm5      # xmm5 = x[j]
    
    # tmp[i] += A[i*n + j] * x[j]
    mulsd   %xmm5, %xmm4            # xmm4 = A[i*n + j] * x[j]
    addsd   %xmm4, %xmm2            # xmm2 += A[i*n + j] * x[j]
    
    # Load B[i*n + j], x[j] (already in xmm5)
    mov     %r10, %rax              # rax = i
    imul    %rdi, %rax              # rax = i*n
    add     %r11, %rax              # rax = i*n + j
    shl     $3, %rax                # rax = (i*n + j)*8
    movsd   (%rdx, %rax), %xmm4     # xmm4 = B[i*n + j]
    
    # y[i] += B[i*n + j] * x[j]
    mulsd   %xmm5, %xmm4            # xmm4 = B[i*n + j] * x[j]
    addsd   %xmm4, %xmm3            # xmm3 += B[i*n + j] * x[j]
    
    # j++
    inc     %r11
    jmp     .L_inner_loop
    
.L_inner_done:
    # y[i] = alpha * tmp[i] + beta * y[i]
    movsd   %xmm2, %xmm4            # xmm4 = tmp[i]
    mulsd   %xmm0, %xmm4            # xmm4 = alpha * tmp[i]
    
    movsd   %xmm3, %xmm5            # xmm5 = y[i]
    mulsd   %xmm1, %xmm5            # xmm5 = beta * y[i]
    
    addsd   %xmm5, %xmm4            # xmm4 = alpha * tmp[i] + beta * y[i]
    
    # Store tmp[i] and y[i]
    mov     %r10, %rax              # rax = i
    shl     $3, %rax                # rax = i*8
    movsd   %xmm2, (%rcx, %rax)     # tmp[i] = xmm2
    movsd   %xmm4, (%r9, %rax)      # y[i] = xmm4
    
    # i++
    inc     %r10
    jmp     .L_outer_loop
    
.L_done:
    ret
