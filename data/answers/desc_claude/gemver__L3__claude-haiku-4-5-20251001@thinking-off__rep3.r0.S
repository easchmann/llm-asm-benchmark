/* gemver implementation in x86-64 assembly */

.globl gemver

gemver:
    /* Arguments (System V AMD64 ABI):
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = u1
       rcx = v1
       r8 = u2
       r9 = v2
       Stack: [rsp] = return address
              [rsp+8] = w
              [rsp+16] = x
              [rsp+24] = y
              [rsp+32] = z
    */
    
    push rbp
    mov rbp, rsp
    sub rsp, 64
    
    /* Save callee-saved registers */
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    /* Save arguments to stack for later use */
    mov [rbp-8], rdi        /* n */
    movsd [rbp-16], xmm0    /* alpha */
    movsd [rbp-24], xmm1    /* beta */
    mov [rbp-32], rsi       /* A */
    mov [rbp-40], rdx       /* u1 */
    mov [rbp-48], rcx       /* v1 */
    mov [rbp-56], r8        /* u2 */
    mov [rbp-64], r9        /* v2 */
    
    /* Load w, x, y, z from stack */
    mov r12, [rbp+16]       /* w */
    mov r13, [rbp+24]       /* x */
    mov r14, [rbp+32]       /* y */
    mov r15, [rbp+40]       /* z */
    
    mov rdi, [rbp-8]        /* n */
    mov rsi, [rbp-32]       /* A */
    mov rdx, [rbp-40]       /* u1 */
    mov rcx, [rbp-48]       /* v1 */
    
    /* Phase 1: Update A with outer product of u1 and v1 */
    xor r10, r10            /* i = 0 */
.loop1_i:
    cmp r10, rdi
    jge .loop1_done
    
    vmovsd xmm2, [rdx + r10*8]  /* u1[i] */
    xor r11, r11            /* j = 0 */
    
.loop1_j:
    cmp r11, rdi
    jge .loop1_j_done
    
    /* A[i*n + j] += u1[i] * v1[j] */
    mov rax, r10
    imul rax, rdi
    add rax, r11
    vmovsd xmm3, [rsi + rax*8]
    vmovsd xmm4, [rcx + r11*8]
    vmulsd xmm4, xmm2, xmm4
    vaddsd xmm3, xmm3, xmm4
    vmovsd [rsi + rax*8], xmm3
    
    inc r11
    jmp .loop1_j
    
.loop1_j_done:
    inc r10
    jmp .loop1_i
    
.loop1_done:
    /* Phase 2: Update A with outer product of u2 and v2 */
    mov rdx, [rbp-56]       /* u2 */
    mov rcx, [rbp-48]
    mov rcx, [rbp+40]       /* v2 from stack calculation: rbp+8+32 = rbp+40 */
    
    /* Actually we need to recalculate: 
       Stack layout: return addr at [rsp+original], then pushed rbp, pushed registers
       Original arguments: w at [rbp+16], x at [rbp+24], y at [rbp+32], z at [rbp+40]
    */
    
    /* Get v2 - it's the 5th parameter on stack after return addr
       After "call gemver": [rsp] = ret addr, [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
       But we pushed rbp and registers, so adjust
    */
    mov rcx, [rbp+40]       /* v2 - 5th stack parameter */
    
    xor r10, r10            /* i = 0 */
.loop2_i:
    cmp r10, rdi
    jge .loop2_done
    
    mov rdx, [rbp-56]       /* u2 */
    vmovsd xmm2, [rdx + r10*8]  /* u2[i] */
    xor r11, r11            /* j = 0 */
    
.loop2_j:
    cmp r11, rdi
    jge .loop2_j_done
    
    /* A[i*n + j] += u2[i] * v2[j] */
    mov rax, r10
    imul rax, rdi
    add rax, r11
    vmovsd xmm3, [rsi + rax*8]
    vmovsd xmm4, [rcx + r11*8]
    vmulsd xmm4, xmm2, xmm4
    vaddsd xmm3, xmm3, xmm4
    vmovsd [rsi + rax*8], xmm3
    
    inc r11
    jmp .loop2_j
    
.loop2_j_done:
    inc r10
    jmp .loop2_i
    
.loop2_done:
    /* Phase 3: x = x + beta * A^T * y */
    vmovsd xmm1, [rbp-24]   /* beta */
    
    xor r10, r10            /* j = 0 (for A^T rows) */
.loop3_j:
    cmp r10, rdi
    jge .loop3_done
    
    vxorpd xmm2, xmm2, xmm2 /* sum = 0 */
    xor r11, r11            /* i = 0 */
    
.loop3_i:
    cmp r11, rdi
    jge .loop3_i_done
    
    /* sum += A[i*n + j] * y[i] */
    mov rax, r11
    imul rax, rdi
    add rax, r10
    vmovsd xmm3, [rsi + rax*8]
    vmovsd xmm4, [r14 + r11*8]  /* y[i] */
    vmulsd xmm3, xmm3, xmm4
    vaddsd xmm2, xmm2, xmm3
    
    inc r11
    jmp .loop3_i
    
.loop3_i_done:
    /* x[j] += beta * sum */
    vmulsd xmm2, xmm1, xmm2
    vmovsd xmm3, [r13 + r10*8]
    vaddsd xmm3, xmm3, xmm2
    vmovsd [r13 + r10*8], xmm3
    
    inc r10
    jmp .loop3_j
    
.loop3_done:
    /* Phase 4: x = x + z */
    xor r10, r10            /* i = 0 */
.loop4:
    cmp r10, rdi
    jge .loop4_done
    
    vmovsd xmm2, [r13 + r10*8]  /* x[i] */
    vmovsd xmm3, [r15 + r10*8]  /* z[i] */
    vaddsd xmm2, xmm2, xmm3
    vmovsd [r13 + r10*8], xmm2
    
    inc r10
    jmp .loop4
    
.loop4_done:
    /* Phase 5: w = w + alpha * A * x */
    vmovsd xmm0, [rbp-16]   /* alpha */
    
    xor r10, r10            /* i = 0 */
.loop5_i:
    cmp r10, rdi
    jge .loop5_done
    
    vxorpd xmm2, xmm2, xmm2 /* sum = 0 */
    xor r11, r11            /* j = 0 */
    
.loop5_j:
    cmp r11, rdi
    jge .loop5_j_done
    
    /* sum += A[i*n + j] * x[j] */
    mov rax, r10
    imul rax, rdi
    add rax, r11
    vmovsd xmm3, [rsi + rax*8]
    vmovsd xmm4, [r13 + r11*8]  /* x[j] */
    vmulsd xmm3, xmm3, xmm4
    vaddsd xmm2, xmm2, xmm3
    
    inc r11
    jmp .loop5_j
    
.loop5_j_done:
    /* w[i] += alpha * sum */
    vmulsd xmm2, xmm0, xmm2
    vmovsd xmm3, [r12 + r10*8]
    vaddsd xmm3, xmm3, xmm2
    vmovsd [r12 + r10*8], xmm3
    
    inc r10
    jmp .loop5_i
    
.loop5_done:
    /* Restore registers and return */
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret
