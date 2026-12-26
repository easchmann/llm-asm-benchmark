.section .text
.globl mm3
.type mm3, @function

mm3:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp+8] = A, [rsp+16] = B, [rsp+24] = F
    # [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
    
    push rbp
    mov rbp, rsp
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    sub rsp, 48
    
    # Load array pointers from arguments
    mov rax, [rbp + 16]   # A
    mov r10, [rbp + 24]   # B
    mov r11, [rbp + 32]   # F
    mov r12, [rbp + 40]   # C
    mov r13, [rbp + 48]   # D
    mov r14, [rbp + 56]   # G
    
    # Store pointers in local space
    mov [rsp], rax        # A
    mov [rsp + 8], r10    # B
    mov [rsp + 16], r11   # F
    mov [rsp + 24], r12   # C
    mov [rsp + 32], r13   # D
    mov [rsp + 40], r14   # G
    
    # ============ FIRST: E = A * B ============
    # E[i][j] = sum over k of A[i][k] * B[k][j]
    
    xor r15, r15          # i = 0
.L_e_i_loop:
    cmp r15, rdi          # i < ni
    jge .L_e_done
    
    xor rbx, rbx          # j = 0
.L_e_j_loop:
    cmp rbx, rsi          # j < nj
    jge .L_e_i_next
    
    xorpd xmm0, xmm0      # sum = 0
    xor r14, r14          # k = 0
    
.L_e_k_loop:
    cmp r14, rdx          # k < nk
    jge .L_e_k_done
    
    # Load A[i][k]
    mov r12, r15
    imul r12, rdx
    add r12, r14
    mov rax, [rsp]
    movsd xmm1, [rax + r12*8]
    
    # Load B[k][j]
    mov r13, r14
    imul r13, rsi
    add r13, rbx
    mov r10, [rsp + 8]
    movsd xmm2, [r10 + r13*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r14
    jmp .L_e_k_loop
    
.L_e_k_done:
    # Store E[i][j]
    mov r12, r15
    imul r12, rsi
    add r12, rbx
    movsd [r9 + r12*8], xmm0
    
    inc rbx
    jmp .L_e_j_loop
    
.L_e_i_next:
    inc r15
    jmp .L_e_i_loop
    
.L_e_done:
    # ============ SECOND: F = C * D ============
    # F[i][j] = sum over k of C[i][k] * D[k][j]
    # C is nj x nm, D is nm x nl, F is nj x nl
    
    xor r15, r15          # i = 0
.L_f_i_loop:
    cmp r15, rsi          # i < nj
    jge .L_f_done
    
    xor rbx, rbx          # j = 0
.L_f_j_loop:
    cmp rbx, rcx          # j < nl
    jge .L_f_i_next
    
    xorpd xmm0, xmm0      # sum = 0
    xor r14, r14          # k = 0
    
.L_f_k_loop:
    cmp r14, r8           # k < nm
    jge .L_f_k_done
    
    # Load C[i][k]
    mov r12, r15
    imul r12, r8
    add r12, r14
    mov r13, [rsp + 24]
    movsd xmm1, [r13 + r12*8]
    
    # Load D[k][j]
    mov r12, r14
    imul r12, rcx
    add r12, rbx
    mov r13, [rsp + 32]
    movsd xmm2, [r13 + r12*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r14
    jmp .L_f_k_loop
    
.L_f_k_done:
    # Store F[i][j]
    mov r12, r15
    imul r12, rcx
    add r12, rbx
    mov r13, [rsp + 16]
    movsd [r13 + r12*8], xmm0
    
    inc rbx
    jmp .L_f_j_loop
    
.L_f_i_next:
    inc r15
    jmp .L_f_i_loop
    
.L_f_done:
    # ============ THIRD: G = E * F ============
    # G[i][j] = sum over k of E[i][k] * F[k][j]
    # E is ni x nj, F is nj x nl, G is ni x nl
    
    xor r15, r15          # i = 0
.L_g_i_loop:
    cmp r15, rdi          # i < ni
    jge .L_g_done
    
    xor rbx, rbx          # j = 0
.L_g_j_loop:
    cmp rbx, rcx          # j < nl
    jge .L_g_i_next
    
    xorpd xmm0, xmm0      # sum = 0
    xor r14, r14          # k = 0
    
.L_g_k_loop:
    cmp r14, rsi          # k < nj
    jge .L_g_k_done
    
    # Load E[i][k]
    mov r12, r15
    imul r12, rsi
    add r12, r14
    movsd xmm1, [r9 + r12*8]
    
    # Load F[k][j]
    mov r12, r14
    imul r12, rcx
    add r12, rbx
    mov r13, [rsp + 16]
    movsd xmm2, [r13 + r12*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r14
    jmp .L_g_k_loop
    
.L_g_k_done:
    # Store G[i][j]
    mov r12, r15
    imul r12, rcx
    add r12, rbx
    mov r13, [rsp + 40]
    movsd [r13 + r12*8], xmm0
    
    inc rbx
    jmp .L_g_j_loop
    
.L_g_i_next:
    inc r15
    jmp .L_g_i_loop
    
.L_g_done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
