.globl gemver
.type gemver, @function
gemver:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rsp+8] = w
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 32
    
    mov r12, rdi            # r12 = n
    movsd [rsp], xmm0       # save alpha
    movsd [rsp+8], xmm1     # save beta
    mov r13, rsi            # r13 = A
    mov r14, rdx            # r14 = u1
    
    # Get w, x, y, z from stack
    mov rbx, [rbp+16]       # rbx = w
    mov r8, [rbp+24]        # r8 = x
    mov r9, [rbp+32]        # r9 = y
    mov r10, [rbp+40]       # r10 = z
    
    # Also need u2, v2
    mov r11, [rbp+56]       # r11 = v1 from arg
    
    # Let's recalculate: arguments are in order
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # Stack: [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    mov rbx, [rbp+16]       # w
    mov r10, [rbp+24]       # x
    mov r11, [rbp+32]       # y
    mov r8, [rbp+40]        # z
    
    # Actually need to be more careful with calling convention
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    mov rbx, [rbp+16]       # w
    mov r10, [rbp+24]       # x
    mov r11, [rbp+32]       # y
    mov r12, [rbp+40]       # z
    
    # Reset: r12 = n from rdi
    mov r12, rdi
    mov rbx, [rbp+16]       # rbx = w
    mov r10, [rbp+24]       # r10 = x
    mov r11, [rbp+32]       # r11 = y
    mov r13, [rbp+40]       # r13 = z
    
    xor rax, rax
    cmp r12, 0
    jle .done
    
    # Phase 1: A = A + u1*v1 + u2*v2
    xor r14, r14            # i = 0
.loop1_i:
    cmp r14, r12
    jge .phase2
    
    xor r15, r15            # j = 0
.loop1_j:
    cmp r15, r12
    jge .loop1_i_next
    
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    mov rax, r14
    imul rax, r12
    add rax, r15
    
    movsd xmm2, [rsi+rax*8]     # A[i*n+j]
    movsd xmm3, [rdx+r14*8]     # u1[i]
    movsd xmm4, [rcx+r15*8]     # v1[j]
    mulsd xmm3, xmm4
    movsd xmm5, [r8+r14*8]      # u2[i]
    movsd xmm6, [r9+r15*8]      # v2[j]
    mulsd xmm5, xmm6
    addsd xmm3, xmm5
    addsd xmm2, xmm3
    movsd [rsi+rax*8], xmm2
    
    inc r15
    jmp .loop1_j
    
.loop1_i_next:
    inc r14
    jmp .loop1_i
    
.phase2:
    # x[i] += beta * A[j*n+i] * y[j] for all j
    xor r14, r14            # i = 0
.loop2_i:
    cmp r14, r12
    jge .phase3
    
    xor r15, r15            # j = 0
.loop2_j:
    cmp r15, r12
    jge .loop2_i_next
    
    # x[i] += beta * A[j*n+i] * y[j]
    mov rax, r15
    imul rax, r12
    add rax, r14
    
    movsd xmm2, [r10+r14*8]     # x[i]
    movsd xmm3, [rsp+8]         # beta
    movsd xmm4, [rsi+rax*8]     # A[j*n+i]
    movsd xmm5, [r11+r15*8]     # y[j]
    mulsd xmm4, xmm5
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    movsd [r10+r14*8], xmm2
    
    inc r15
    jmp .loop2_j
    
.loop2_i_next:
    inc r14
    jmp .loop2_i
    
.phase3:
    # x[i] += z[i]
    xor r14, r14
.loop3:
    cmp r14, r12
    jge .phase4
    
    movsd xmm2, [r10+r14*8]     # x[i]
    movsd xmm3, [r13+r14*8]     # z[i]
    addsd xmm2, xmm3
    movsd [r10+r14*8], xmm2
    
    inc r14
    jmp .loop3
    
.phase4:
    # w[i] += alpha * A[i*n+j] * x[j]
    xor r14, r14            # i = 0
.loop4_i:
    cmp r14, r12
    jge .done
    
    xor r15, r15            # j = 0
.loop4_j:
    cmp r15, r12
    jge .loop4_i_next
    
    # w[i] += alpha * A[i*n+j] * x[j]
    mov rax, r14
    imul rax, r12
    add rax, r15
    
    movsd xmm2, [rbx+r14*8]     # w[i]
    movsd xmm3, [rsp]           # alpha
    movsd xmm4, [rsi+rax*8]     # A[i*n+j]
    movsd xmm5, [r10+r15*8]     # x[j]
    mulsd xmm4, xmm5
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    movsd [rbx+r14*8], xmm2
    
    inc r15
    jmp .loop4_j
    
.loop4_i_next:
    inc r14
    jmp .loop4_i
    
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
