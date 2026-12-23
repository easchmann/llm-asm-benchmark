.globl mvt
mvt:
    // Arguments (System V AMD64 ABI):
    // rdi = n (long)
    // rsi = x1 (double *)
    // rdx = x2 (double *)
    // rcx = y_1 (const double *)
    // r8 = y_2 (const double *)
    // r9 = A (const double *)
    
    test rdi, rdi
    jz .done
    
    // First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xor r10d, r10d      // i = 0
.L1i:
    cmp r10d, edi
    jge .L1i_end
    
    // Load x1[i]
    mov rax, r10
    imul rax, 8
    movsd xmm0, [rsi + rax]
    
    // j loop
    xor r11d, r11d      // j = 0
.L1j:
    cmp r11d, edi
    jge .L1j_end
    
    // Compute offset for A[i*n + j]
    mov rax, r10
    imul rax, rdi       // rax = i * n
    add rax, r11        // rax = i * n + j
    imul rax, 8         // rax = (i * n + j) * 8
    
    // Load A[i*n + j] and y_1[j], multiply, add to x1[i]
    movsd xmm1, [r9 + rax]      // A[i*n + j]
    mov rax, r11
    imul rax, 8         // j * 8
    movsd xmm2, [rcx + rax]     // y_1[j]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11d
    jmp .L1j
    
.L1j_end:
    // Store x1[i]
    mov rax, r10
    imul rax, 8
    movsd [rsi + rax], xmm0
    
    inc r10d
    jmp .L1i
    
.L1i_end:
    // Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    xor r10d, r10d      // i = 0
.L2i:
    cmp r10d, edi
    jge .L2i_end
    
    // Load x2[i]
    mov rax, r10
    imul rax, 8
    movsd xmm0, [rdx + rax]
    
    // j loop
    xor r11d, r11d      // j = 0
.L2j:
    cmp r11d, edi
    jge .L2j_end
    
    // Compute offset for A[j*n + i]
    mov rax, r11
    imul rax, rdi       // rax = j * n
    add rax, r10        // rax = j * n + i
    imul rax, 8         // rax = (j * n + i) * 8
    
    // Load A[j*n + i] and y_2[j], multiply, add to x2[i]
    movsd xmm1, [r9 + rax]      // A[j*n + i]
    mov rax, r11
    imul rax, 8         // j * 8
    movsd xmm2, [r8 + rax]      // y_2[j]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11d
    jmp .L2j
    
.L2j_end:
    // Store x2[i]
    mov rax, r10
    imul rax, 8
    movsd [rdx + rax], xmm0
    
    inc r10d
    jmp .L2i
    
.L2i_end:
.done:
    ret
