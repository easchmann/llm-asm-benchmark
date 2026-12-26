.globl gemm
.align 16
gemm:
    # Arguments (System V x86-64 calling convention):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12          # r12 = ni
    mov %rsi, %r13          # r13 = nj
    mov %rdx, %r14          # r14 = nk
    movapd %xmm0, %xmm8     # xmm8 = alpha
    movapd %xmm1, %xmm9     # xmm9 = beta
    mov %rcx, %r15          # r15 = C
    mov %r8, %r10           # r10 = A
    mov %r9, %r11           # r11 = B
    
    xor %rbx, %rbx          # rbx = i (row counter for C)
    
.L_row_loop:
    cmp %rbx, %r12
    jle .L_done
    
    # For row i, first scale C[i][*] by beta
    xor %rcx, %rcx          # rcx = j (column counter)
    
.L_beta_loop:
    cmp %rcx, %r13
    jle .L_beta_done
    
    # C[i*nj + j]
    mov %rbx, %rax
    imul %r13, %rax
    add %rcx, %rax
    
    # Scale by beta
    movsd (%r15,%rax,8), %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    
    inc %rcx
    jmp .L_beta_loop
    
.L_beta_done:
    # Now accumulate: for each k, add alpha * A[i][k] * B[k][*]
    xor %rdx, %rdx          # rdx = k (accumulation counter)
    
.L_k_loop:
    cmp %rdx, %r14
    jle .L_k_done
    
    # Get A[i][k]
    mov %rbx, %rax
    imul %r14, %rax
    add %rdx, %rax
    movsd (%r10,%rax,8), %xmm10    # xmm10 = A[i][k]
    mulsd %xmm8, %xmm10            # xmm10 = alpha * A[i][k]
    
    # For this k, iterate over j
    xor %rcx, %rcx          # rcx = j
    
.L_j_loop:
    cmp %rcx, %r13
    jle .L_j_done
    
    # Get B[k][j]
    mov %rdx, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r11,%rax,8), %xmm0     # xmm0 = B[k][j]
    
    # Get C[i][j]
    mov %rbx, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1     # xmm1 = C[i][j]
    
    # C[i][j] += alpha * A[i][k] * B[k][j]
    movapd %xmm10, %xmm2
    mulsd %xmm0, %xmm2             # xmm2 = alpha * A[i][k] * B[k][j]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r15,%rax,8)
    
    inc %rcx
    jmp .L_j_loop
    
.L_j_done:
    inc %rdx
    jmp .L_k_loop
    
.L_k_done:
    inc %rbx
    jmp .L_row_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
