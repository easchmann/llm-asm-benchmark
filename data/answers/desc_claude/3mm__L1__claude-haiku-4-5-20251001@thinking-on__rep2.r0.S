.globl mm3
.type mm3, @function
mm3:
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    sub $8, %rsp
    
    mov %r9, (%rsp)  # Save E pointer
    
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E (saved)
    # Arguments on stack: [rsp+56]=A, [rsp+64]=B, [rsp+72]=F, [rsp+80]=C, [rsp+88]=D, [rsp+96]=G
    
    # Compute E = A * B (ni x nk) * (nk x nj)
    xor %rax, %rax  # i = 0
.E_i:
    cmp %rdi, %rax
    jge .F_start
    
    xor %rbx, %rbx  # j = 0
.E_j:
    cmp %rsi, %rbx
    jge .E_i_inc
    
    pxor %xmm0, %xmm0  # sum = 0
    xor %r9, %r9  # k = 0
.E_k:
    cmp %rdx, %r9
    jge .E_k_done
    
    # A[i*nk + k]
    mov %rax, %r10
    imul %rdx, %r10  # r10 = i * nk
    add %r9, %r10
    mov 56(%rsp), %r11  # A
    movsd (%r11, %r10, 8), %xmm1
    
    # B[k*nj + j]
    mov %r9, %r10
    imul %rsi, %r10  # r10 = k * nj
    add %rbx, %r10
    mov 64(%rsp), %r11  # B
    movsd (%r11, %r10, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp .E_k
    
.E_k_done:
    # Store E[i*nj + j]
    mov %rax, %r10
    imul %rsi, %r10  # r10 = i * nj
    add %rbx, %r10
    mov (%rsp), %r11  # E
    movsd %xmm0, (%r11, %r10, 8)
    
    inc %rbx
    jmp .E_j
    
.E_i_inc:
    inc %rax
    jmp .E_i
    
.F_start:
    # Compute F = C * D (nj x nm) * (nm x nl)
    xor %rax, %rax  # i = 0
.F_i:
    cmp %rsi, %rax  # i < nj
    jge .G_start
    
    xor %rbx, %rbx  # j = 0
.F_j:
    cmp %rcx, %rbx  # j < nl
    jge .F_i_inc
    
    pxor %xmm0, %xmm0  # sum = 0
    xor %r9, %r9  # k = 0
.F_k:
    cmp %r8, %r9  # k < nm
    jge .F_k_done
    
    # C[i*nm + k]
    mov %rax, %r10
    imul %r8, %r10  # r10 = i * nm
    add %r9, %r10
    mov 80(%rsp), %r11  # C
    movsd (%r11, %r10, 8), %xmm1
    
    # D[k*nl + j]
    mov %r9, %r10
    imul %rcx, %r10  # r10 = k * nl
    add %rbx, %r10
    mov 88(%rsp), %r11  # D
    movsd (%r11, %r10, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp .F_k
    
.F_k_done:
    # Store F[i*nl + j]
    mov %rax, %r10
    imul %rcx, %r10  # r10 = i * nl
    add %rbx, %r10
    mov 72(%rsp), %r11  # F
    movsd %xmm0, (%r11, %r10, 8)
    
    inc %rbx
    jmp .F_j
    
.F_i_inc:
    inc %rax
    jmp .F_i
    
.G_start:
    # Compute G = E * F (ni x nj) * (nj x nl)
    xor %rax, %rax  # i = 0
.G_i:
    cmp %rdi, %rax  # i < ni
    jge .done
    
    xor %rbx, %rbx  # j = 0
.G_j:
    cmp %rcx, %rbx  # j < nl
    jge .G_i_inc
    
    pxor %xmm0, %xmm0  # sum = 0
    xor %r9, %r9  # k = 0
.G_k:
    cmp %rsi, %r9  # k < nj
    jge .G_k_done
    
    # E[i*nj + k]
    mov %rax, %r10
    imul %rsi, %r10  # r10 = i * nj
    add %r9, %r10
    mov (%rsp), %r11  # E
    movsd (%r11, %r10, 8), %xmm1
    
    # F[k*nl + j]
    mov %r9, %r10
    imul %rcx, %r10  # r10 = k * nl
    add %rbx, %r10
    mov 72(%rsp), %r11  # F
    movsd (%r11, %r10, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp .G_k
    
.G_k_done:
    # Store G[i*nl + j]
    mov %rax, %r10
    imul %rcx, %r10  # r10 = i * nl
    add %rbx, %r10
    mov 96(%rsp), %r11  # G
    movsd %xmm0, (%r11, %r10, 8)
    
    inc %rbx
    jmp .G_j
    
.G_i_inc:
    inc %rax
    jmp .G_i
    
.done:
    add $8, %rsp
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
