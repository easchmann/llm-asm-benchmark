.globl trmm
trmm:
    xor %r9, %r9        # i = 0
.L_i_loop:
    cmp %rdi, %r9
    jge .L_exit
    
    xor %r10, %r10      # j = 0
.L_j_loop:
    cmp %rsi, %r10
    jge .L_next_i
    
    # Load B[i,j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rcx, %rax, 8), %xmm1
    
    # Sum: k from i+1 to m-1
    lea 1(%r9), %r11
.L_k_loop:
    cmp %rdi, %r11
    jge .L_k_done
    
    # A[k,i]
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rdx, %rax, 8), %xmm2
    
    # B[k,j]
    mov %r11, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rcx, %rax, 8), %xmm3
    
    # Accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .L_k_loop
    
.L_k_done:
    # B[i,j] = alpha * accumulated
    mulsd %xmm0, %xmm1
    
    # Store B[i,j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd %xmm1, (%rcx, %rax, 8)
    
    inc %r10
    jmp .L_j_loop
    
.L_next_i:
    inc %r9
    jmp .L_i_loop
    
.L_exit:
    ret
