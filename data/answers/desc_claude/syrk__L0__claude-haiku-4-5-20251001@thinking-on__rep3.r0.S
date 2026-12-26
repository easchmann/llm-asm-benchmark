.globl syrk

syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = m (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = C (double*)
    # rcx = A (double*)
    
    # Save callee-saved registers
    push r12
    push r13
    
    # Preserve pointer arguments in callee-saved registers
    mov r12, rdx        # r12 = C
    mov r13, rcx        # r13 = A
    
    # i loop: for i = 0 to n-1
    xor r8, r8          # i = 0
    
.outer_loop:
    cmp r8, rdi         # if i >= n
    jge .done
    
    # Cache i*n
    mov r9, r8
    imul r9, rdi        # r9 = i*n
    
    # Beta loop: multiply C[i*n + 0..i] by beta
    # for j = 0 to i
    xor r10, r10        # j = 0
    
.beta_loop:
    cmp r10, r8         # if j > i
    jg .beta_loop_done
    
    # C[i*n + j] *= beta
    mov r11, r9
    add r11, r10        # r11 = i*n + j
    movsd xmm2, [r12 + r11*8]
    mulsd xmm2, xmm1
    movsd [r12 + r11*8], xmm2
    
    inc r10
    jmp .beta_loop
    
.beta_loop_done:
    
    # K loop: for k = 0 to m-1
    xor r11, r11        # k = 0
    
.k_loop:
    cmp r11, rsi        # if k >= m
    jge .k_loop_done
    
    # Load A[i*m + k]
    mov rax, r8
    imul rax, rsi       # rax = i*m
    mov rcx, rax
    add rcx, r11        # rcx = i*m + k
    movsd xmm2, [r13 + rcx*8]
    mulsd xmm2, xmm0    # xmm2 = alpha * A[i*m + k]
    
    # J loop: for j = 0 to i
    xor r10, r10        # j = 0
    
.j_loop:
    cmp r10, r8         # if j > i
    jg .j_loop_done
    
    # Load A[j*m + k]
    mov rcx, r10
    imul rcx, rsi       # rcx = j*m
    add rcx, r11        # rcx = j*m + k
    movsd xmm3, [r13 + rcx*8]
    
    # Update C[i*n + j]
    mov rcx, r9
    add rcx, r10        # rcx = i*n + j
    movsd xmm4, [r12 + rcx*8]
    movsd xmm5, xmm2
    mulsd xmm5, xmm3
    addsd xmm4, xmm5
    movsd [r12 + rcx*8], xmm4
    
    inc r10
    jmp .j_loop
    
.j_loop_done:
    inc r11
    jmp .k_loop
    
.k_loop_done:
    inc r8
    jmp .outer_loop
    
.done:
    pop r13
    pop r12
    ret
