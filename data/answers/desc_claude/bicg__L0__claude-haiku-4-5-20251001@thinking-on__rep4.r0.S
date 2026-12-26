.globl bicg
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
    
    # Initialize s to 0
    xorpd xmm0, xmm0
    xor rax, rax
    
.L_init_s:
    cmp rax, rdi
    jge .L_init_s_done
    movsd [rcx + rax*8], xmm0
    add rax, 1
    jmp .L_init_s
    
.L_init_s_done:
    mov r10, [rsp + 8]  # r10 = r
    xor r11, r11        # i = 0
    
.L_outer:
    cmp r11, rsi
    jge .L_done
    
    # q[i] = 0.0
    xorpd xmm0, xmm0
    movsd [r8 + r11*8], xmm0
    
    # Load r[i]
    movsd xmm1, [r10 + r11*8]
    
    # Calculate row offset: i*m
    mov rax, r11
    imul rax, rdi
    
    # Inner loop over j
    xor r12, r12
    
.L_inner:
    cmp r12, rdi
    jge .L_inner_done
    
    # Calculate index for A[i*m + j]
    mov rbx, rax
    add rbx, r12
    
    # Load A[i*m + j]
    movsd xmm2, [rdx + rbx*8]
    
    # s[j] += r[i] * A[i*m + j]
    movsd xmm3, [rcx + r12*8]
    movsd xmm4, xmm2
    mulsd xmm4, xmm1
    addsd xmm3, xmm4
    movsd [rcx + r12*8], xmm3
    
    # q[i] += A[i*m + j] * p[j]
    movsd xmm4, [r9 + r12*8]
    movsd xmm5, [r8 + r11*8]
    mulsd xmm2, xmm4
    addsd xmm5, xmm2
    movsd [r8 + r11*8], xmm5
    
    add r12, 1
    jmp .L_inner
    
.L_inner_done:
    add r11, 1
    jmp .L_outer
    
.L_done:
    ret
