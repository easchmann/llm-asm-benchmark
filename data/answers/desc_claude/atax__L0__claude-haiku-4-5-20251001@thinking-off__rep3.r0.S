.globl atax

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # Stack-aligned at entry (return address is on stack)
    
    # Early exit if m or n is 0
    test    %rdi, %rdi
    jz      .return
    test    %rsi, %rsi
    jz      .return
    
    # Initialize y to 0.0
    xorpd   %xmm0, %xmm0        # xmm0 = 0.0
    xor     %r10, %r10          # j = 0
    
.init_y_loop:
    cmp     %r10, %rsi          # if (j >= n)
    jge     .init_y_done
    movsd   %xmm0, (%r8,%r10,8) # y[j] = 0.0
    inc     %r10
    jmp     .init_y_loop
    
.init_y_done:
    # Main loop: for (long i = 0; i < m; i++)
    xor     %r10, %r10          # i = 0
    
.main_loop:
    cmp     %r10, %rdi          # if (i >= m)
    jge     .main_loop_done
    
    # tmp[i] = 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r10,8) # tmp[i] = 0.0
    
    # Inner loop 1: compute tmp[i] = sum(A[i*n + j] * x[j])
    xor     %r11, %r11          # j = 0
    xorpd   %xmm1, %xmm1        # sum = 0.0
    
.inner_loop1:
    cmp     %r11, %rsi          # if (j >= n)
    jge     .inner_loop1_done
    
    # tmp[i] += A[i*n + j] * x[j]
    mov     %r10, %rax
    imul    %rsi, %rax          # rax = i*n
    add     %r11, %rax          # rax = i*n + j
    movsd   (%rdx,%rax,8), %xmm2  # xmm2 = A[i*n + j]
    movsd   (%rcx,%r11,8), %xmm3  # xmm3 = x[j]
    mulsd   %xmm3, %xmm2        # xmm2 = A[i*n + j] * x[j]
    addsd   %xmm2, %xmm1        # sum += A[i*n + j] * x[j]
    
    inc     %r11
    jmp     .inner_loop1
    
.inner_loop1_done:
    # Store tmp[i]
    movsd   %xmm1, (%r9,%r10,8)
    
    # Inner loop 2: compute y[j] += A[i*n + j] * tmp[i]
    xor     %r11, %r11          # j = 0
    
.inner_loop2:
    cmp     %r11, %rsi          # if (j >= n)
    jge     .inner_loop2_done
    
    # y[j] += A[i*n + j] * tmp[i]
    mov     %r10, %rax
    imul    %rsi, %rax          # rax = i*n
    add     %r11, %rax          # rax = i*n + j
    movsd   (%rdx,%rax,8), %xmm2  # xmm2 = A[i*n + j]
    movsd   (%r9,%r10,8), %xmm3   # xmm3 = tmp[i]
    mulsd   %xmm3, %xmm2        # xmm2 = A[i*n + j] * tmp[i]
    movsd   (%r8,%r11,8), %xmm4   # xmm4 = y[j]
    addsd   %xmm2, %xmm4        # xmm4 = y[j] + A[i*n + j] * tmp[i]
    movsd   %xmm4, (%r8,%r11,8) # y[j] = y[j] + A[i*n + j] * tmp[i]
    
    inc     %r11
    jmp     .inner_loop2
    
.inner_loop2_done:
    inc     %r10
    jmp     .main_loop
    
.main_loop_done:
.return:
    ret
