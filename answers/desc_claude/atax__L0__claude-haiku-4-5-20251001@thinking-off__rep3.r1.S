.globl atax

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    test    %rdi, %rdi
    jz      .return
    test    %rsi, %rsi
    jz      .return
    
    # Initialize y[0..n-1] to 0.0
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
    
.init_y:
    cmp     %rax, %rsi
    jge     .init_y_done
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .init_y
    
.init_y_done:
    xor     %r10, %r10          # i = 0
    
.main_loop:
    cmp     %r10, %rdi
    jge     .main_loop_done
    
    # Compute tmp[i]
    xorpd   %xmm1, %xmm1
    xor     %r11, %r11          # j = 0
    
.loop1:
    cmp     %r11, %rsi
    jge     .loop1_done
    
    mov     %r10, %rax
    imul    %rsi, %rax
    add     %r11, %rax
    
    movsd   (%rdx,%rax,8), %xmm2
    movsd   (%rcx,%r11,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    
    inc     %r11
    jmp     .loop1
    
.loop1_done:
    movsd   %xmm1, (%r9,%r10,8)
    
    # Update y
    xor     %r11, %r11
    
.loop2:
    cmp     %r11, %rsi
    jge     .loop2_done
    
    mov     %r10, %rax
    imul    %rsi, %rax
    add     %r11, %rax
    
    movsd   (%rdx,%rax,8), %xmm2
    movsd   (%r9,%r10,8), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   (%r8,%r11,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r8,%r11,8)
    
    inc     %r11
    jmp     .loop2
    
.loop2_done:
    inc     %r10
    jmp     .main_loop
    
.main_loop_done:
.return:
    ret
