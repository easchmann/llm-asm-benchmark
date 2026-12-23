.globl bicg

.section .text
.align 16

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A (pointer to matrix, n x m, row-major)
    # rcx = s (pointer to output vector, m elements)
    # r8 = q (pointer to output vector, n elements)
    # r9 = p (pointer to input vector, m elements)
    # rsp+8 = r (pointer to input vector, n elements) [at entry, before any pushes]
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load r from stack (after all the pushes, it's now at rsp+40)
    # Return addr at rsp+0, saved rbp at rsp+8, saved rbx at rsp+16,
    # saved r12 at rsp+24, saved r13 at rsp+32, saved r14 at rsp+40, saved r15 at rsp+48
    # Original arg at rbp+16 (since rbp points to saved rbp, return is at rbp+8, arg is at rbp+16)
    mov 16(%rbp), %r10      # r10 = r
    
    mov %rdi, %r11          # r11 = m
    mov %rsi, %r12          # r12 = n
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = s
    mov %r8, %r15           # r15 = q
    # r9 = p (already in r9)
    # r10 = r (loaded above)
    
    # Zero out s (m elements)
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rbx, %rbx
.L_zero_s:
    cmp %r11, %rbx
    jge .L_zero_s_done
    vmovsd %xmm0, (%r14, %rbx, 8)
    add $1, %rbx
    jmp .L_zero_s
.L_zero_s_done:
    
    # Zero out q (n elements)
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rbx, %rbx
.L_zero_q:
    cmp %r12, %rbx
    jge .L_zero_q_done
    vmovsd %xmm0, (%r15, %rbx, 8)
    add $1, %rbx
    jmp .L_zero_q
.L_zero_q_done:
    
    # Main loop: iterate through rows of A
    xor %rbx, %rbx          # rbx = i (row index)
.L_row_loop:
    cmp %r12, %rbx
    jge .L_row_loop_done
    
    # Load r[i] once
    vmovsd (%r10, %rbx, 8), %xmm0   # xmm0 = r[i]
    
    xor %rcx, %rcx          # rcx = j (column index)
.L_col_loop:
    cmp %r11, %rcx
    jge .L_col_loop_done
    
    # Calculate offset: A[i*m + j]
    mov %rbx, %rax
    imul %r11, %rax         # rax = i*m
    add %rcx, %rax          # rax = i*m + j
    
    # Load A[i*m + j]
    vmovsd (%r13, %rax, 8), %xmm1
    
    # Update q[i] += A[i*m + j] * p[j]
    vmovsd (%r9, %rcx, 8), %xmm2    # xmm2 = p[j]
    vmulsd %xmm2, %xmm1, %xmm1      # xmm1 = A[i*m + j] * p[j]
    vaddsd (%r15, %rbx, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%r15, %rbx, 8)   # q[i] += A[i*m + j] * p[j]
    
    # Update s[j] += A[i*m + j] * r[i]
    vmovsd (%r13, %rax, 8), %xmm1   # xmm1 = A[i*m + j]
    vmulsd %xmm0, %xmm1, %xmm1      # xmm1 = A[i*m + j] * r[i]
    vaddsd (%r14, %rcx, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%r14, %rcx, 8)   # s[j] += A[i*m + j] * r[i]
    
    add $1, %rcx
    jmp .L_col_loop
.L_col_loop_done:
    
    add $1, %rbx
    jmp .L_row_loop
.L_row_loop_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
