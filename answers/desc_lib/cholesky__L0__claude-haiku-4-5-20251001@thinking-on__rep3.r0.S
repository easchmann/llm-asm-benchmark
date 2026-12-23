.globl cholesky
cholesky:
    # rdi = n, rsi = A
    xor r8, r8          # j = 0
    
.L_j_loop:
    cmp r8, rdi         # if j >= n
    jge .L_return_0
    
    # d = A[j * n + j]
    mov rax, r8
    imul rax, rdi
    add rax, r8
    movsd xmm0, [rsi + rax*8]
    
    # Inner loop k: d -= A[j*n+k]^2
    xor r9, r9
    
.L_k_loop_1:
    cmp r9, r8
    jge .L_k_loop_1_done
    
    mov rax, r8
    imul rax, rdi
    add rax, r9
    movsd xmm1, [rsi + rax*8]
    mulsd xmm1, xmm1
    subsd xmm0, xmm1
    
    inc r9
    jmp .L_k_loop_1
    
.L_k_loop_1_done:
    # if (!(d > 0.0)) return j + 1
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1
    jbe .L_return_error
    
    # d = sqrt(d)
    sqrtsd xmm0, xmm0
    
    # A[j * n + j] = d
    mov rax, r8
    imul rax, rdi
    add rax, r8
    movsd [rsi + rax*8], xmm0
    
    # Loop i from j+1 to n-1
    mov r10, r8
    inc r10
    
.L_i_loop:
    cmp r10, rdi
    jge .L_i_loop_done
    
    # s = A[i * n + j]
    mov rax, r10
    imul rax, rdi
    add rax, r8
    movsd xmm2, [rsi + rax*8]
    
    # Inner loop k: s -= A[i*n+k] * A[j*n+k]
    xor r11, r11
    
.L_k_loop_2:
    cmp r11, r8
    jge .L_k_loop_2_done
    
    mov rax, r10
    imul rax, rdi
    add rax, r11
    movsd xmm3, [rsi + rax*8]
    
    mov rax, r8
    imul rax, rdi
    add rax, r11
    movsd xmm4, [rsi + rax*8]
    
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    
    inc r11
    jmp .L_k_loop_2
    
.L_k_loop_2_done:
    # A[i * n + j] = s / d
    divsd xmm2, xmm0
    
    mov rax, r10
    imul rax, rdi
    add rax, r8
    movsd [rsi + rax*8], xmm2
    
    inc r10
    jmp .L_i_loop
    
.L_i_loop_done:
    inc r8
    jmp .L_j_loop
    
.L_return_0:
    xor rax, rax
    ret
    
.L_return_error:
    mov rax, r8
    inc rax
    ret
