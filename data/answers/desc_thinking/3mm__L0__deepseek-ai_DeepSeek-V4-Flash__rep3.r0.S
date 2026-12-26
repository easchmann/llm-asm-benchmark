.globl mm3
.text

# System V calling convention:
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
# r9 = E, stack: A(8), B(16), F(24), C(32), D(40), G(48)

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Save arguments
    mov %rdi, %r10       # ni
    mov %rsi, %r11       # nj
    mov %rdx, %r12       # nk
    mov %rcx, %r13       # nl
    mov %r8, %r14        # nm
    mov %r9, %r15        # E
    
    # Load stack args
    mov 16(%rbp), %rax   # A
    mov %rax, -64(%rbp)
    mov 24(%rbp), %rax   # B
    mov %rax, -56(%rbp)
    mov 32(%rbp), %rax   # F
    mov %rax, -48(%rbp)
    mov 40(%rbp), %rax   # C
    mov %rax, -40(%rbp)
    mov 48(%rbp), %rax   # D
    mov %rax, -32(%rbp)
    mov 56(%rbp), %rax   # G
    mov %rax, -24(%rbp)

    # Compute E = A * B  (ni x nj)
    xor %rax, %rax          # i = 0
.L_loop_i_E:
    cmp %r10, %rax
    jge .L_end_E
    xor %rbx, %rbx          # j = 0
.L_loop_j_E:
    cmp %r11, %rbx
    jge .L_next_i_E
    
    # Compute dot product for E[i][j]
    mov %rax, %rcx
    imul %r11, %rcx
    add %rbx, %rcx          # index = i*nj + j
    mov %r15, %rdx
    lea (%rdx,%rcx,8), %rdx # &E[i][j]
    
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx)     # E[i][j] = 0
    
    xor %rcx, %rcx          # k = 0
.L_loop_k_E:
    cmp %r12, %rcx
    jge .L_next_j_E
    
    # A[i][k] = A[i*nk + k]
    mov %rax, %rdx
    imul %r12, %rdx
    add %rcx, %rdx          # i*nk + k
    mov -64(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm1
    
    # B[k][j] = B[k*nj + j]
    mov %rcx, %rdx
    imul %r11, %rdx
    add %rbx, %rdx          # k*nj + j
    mov -56(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, (%rdx)     # E[i][j] += prod
    
    inc %rcx
    jmp .L_loop_k_E
.L_next_j_E:
    inc %rbx
    jmp .L_loop_j_E
.L_next_i_E:
    inc %rax
    jmp .L_loop_i_E
.L_end_E:

    # Compute F = C * D  (nj x nl)
    mov -48(%rbp), %rax     # F
    mov %r11, %r9           # nj
    mov %r13, %r8           # nl
    xor %rbx, %rbx          # i = 0
.L_loop_i_F:
    cmp %r9, %rbx
    jge .L_end_F
    xor %rcx, %rcx          # j = 0
.L_loop_j_F:
    cmp %r8, %rcx
    jge .L_next_i_F
    
    # Compute dot product for F[i][j]
    mov %rbx, %rdx
    imul %r8, %rdx
    add %rcx, %rdx          # index = i*nl + j
    lea (%rax,%rdx,8), %rdx
    
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx)     # F[i][j] = 0
    
    xor %rsi, %rsi          # k = 0
.L_loop_k_F:
    cmp %r14, %rsi
    jge .L_next_j_F
    
    # C[i][k] = C[i*nm + k]
    mov %rbx, %rdx
    imul %r14, %rdx
    add %rsi, %rdx
    mov -40(%rbp), %rdi
    movsd (%rdi,%rdx,8), %xmm1
    
    # D[k][j] = D[k*nl + j]
    mov %rsi, %rdx
    imul %r8, %rdx
    add %rcx, %rdx
    mov -32(%rbp), %rdi
    movsd (%rdi,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    mov -48(%rbp), %rdi
    lea (%rdi,%r9,8), %rdi  # stdin trick to access F - actually use saved pointer
    # recompute index:
    mov %rbx, %rdx
    imul %r8, %rdx
    add %rcx, %rdx
    lea (%rdi,%rdx,8), %rdx  # oops, rd i wrong - use scratch
    # I'm going to simplify: use stack to keep F pointer
    # Actually F pointer is in -48(%rbp)
    
    # reload from stack each time
    mov -48(%rbp), %rdi
    mov %rbx, %rdx
    imul %r8, %rdx
    add %rcx, %rdx
    lea (%rdi,%rdx,8), %rdx
    addsd %xmm1, (%rdx)
    
    inc %rsi
    jmp .L_loop_k_F
.L_next_j_F:
    inc %rcx
    jmp .L_loop_j_F
.L_next_i_F:
    inc %rbx
    jmp .L_loop_i_F
.L_end_F:

    # Compute G = E * F  (ni x nl)
    xor %rax, %rax          # i = 0
.L_loop_i_G:
    cmp %r10, %rax
    jge .L_end_G
    xor %rbx, %rbx          # j = 0
.L_loop_j_G:
    cmp %r13, %rbx
    jge .L_next_i_G
    
    # Compute dot product for G[i][j]
    mov %rax, %rcx
    imul %r13, %rcx
    add %rbx, %rcx
    mov -24(%rbp), %rdx
    lea (%rdx,%rcx,8), %rdx
    
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx)     # G[i][j] = 0
    
    xor %rcx, %rcx          # k = 0
.L_loop_k_G:
    cmp %r11, %rcx
    jge .L_next_j_G
    
    # E[i][k] = E[i*nj + k]
    mov %rax, %rdx
    imul %r11, %rdx
    add %rcx, %rdx
    mov %r15, %rsi
    movsd (%rsi,%rdx,8), %xmm1
    
    # F[k][j] = F[k*nl + j]
    mov %rcx, %rdx
    imul %r13, %rdx
    add %rbx, %rdx
    mov -48(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    mov -24(%rbp), %rsi
    mov %rax, %rdx
    imul %r13, %rdx
    add %rbx, %rdx
    addsd %xmm1, (%rsi,%rdx,8)
    
    inc %rcx
    jmp .L_loop_k_G
.L_next_j_G:
    inc %rbx
    jmp .L_loop_j_G
.L_next_i_G:
    inc %rax
    jmp .L_loop_i_G
.L_end_G:

    # Cleanup
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm3, .-mm3
