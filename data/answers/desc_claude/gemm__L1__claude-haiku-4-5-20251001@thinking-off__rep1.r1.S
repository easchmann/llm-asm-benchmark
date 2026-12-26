.globl gemm

.text
gemm:
    # System V AMD64 ABI calling convention:
    # rdi = ni (rows in C and A)
    # rsi = nj (columns in C and B)
    # rdx = nk (columns in A, rows in B)
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C pointer
    # r8 = A pointer
    # r9 = B pointer
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp          # Allocate space for alpha, beta on stack
    
    movsd %xmm0, 0(%rsp)   # [rsp+0] = alpha
    movsd %xmm1, 8(%rsp)   # [rsp+8] = beta
    
    mov %rdi, %r12         # r12 = ni
    mov %rsi, %r13         # r13 = nj
    mov %rdx, %r14         # r14 = nk
    mov %rcx, %r15         # r15 = C
    mov %r8, %rbx          # rbx = A
    # r9 = B (already in r9)
    
    xor %r10, %r10         # r10 = i (row counter)
    
.L_row_loop:
    cmp %r12, %r10
    jge .L_done
    
    # Scale row i of C by beta
    movsd 8(%rsp), %xmm1   # xmm1 = beta
    xor %r11, %r11         # r11 = j
    
.L_scale_loop:
    cmp %r13, %r11
    jge .L_scale_done
    
    # C[i*nj + j] *= beta
    mov %r10, %rax
    imul %r13, %rax        # rax = i*nj
    add %r11, %rax         # rax = i*nj + j
    movsd (%r15, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %r11
    jmp .L_scale_loop
    
.L_scale_done:
    # Loop over k
    xor %rcx, %rcx         # rcx = k
    
.L_k_loop:
    cmp %r14, %rcx
    jge .L_k_done
    
    # Load A[i*nk + k]
    mov %r10, %rax
    imul %r14, %rax        # rax = i*nk
    add %rcx, %rax         # rax = i*nk + k
    movsd (%rbx, %rax, 8), %xmm0  # xmm0 = A[i][k]
    
    movsd 0(%rsp), %xmm1   # xmm1 = alpha
    mulsd %xmm1, %xmm0     # xmm0 = alpha * A[i][k]
    
    # Loop over j
    xor %r11, %r11         # r11 = j
    
.L_j_loop:
    cmp %r13, %r11
    jge .L_j_done
    
    # Load B[k*nj + j]
    mov %rcx, %rax
    imul %r13, %rax        # rax = k*nj
    add %r11, %rax         # rax = k*nj + j
    movsd (%r9, %rax, 8), %xmm2   # xmm2 = B[k][j]
    
    # Compute C[i*nj + j] += alpha*A[i][k] * B[k][j]
    movsd %xmm0, %xmm3     # xmm3 = alpha*A[i][k]
    mulsd %xmm2, %xmm3     # xmm3 = alpha*A[i][k]*B[k][j]
    
    mov %r10, %rax
    imul %r13, %rax        # rax = i*nj
    add %r11, %rax         # rax = i*nj + j
    
    movsd (%r15, %rax, 8), %xmm4  # xmm4 = C[i][j]
    addsd %xmm3, %xmm4            # xmm4 = C[i][j] + alpha*A[i][k]*B[k][j]
    movsd %xmm4, (%r15, %rax, 8)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_done:
    inc %rcx
    jmp .L_k_loop
    
.L_k_done:
    inc %r10
    jmp .L_row_loop
    
.L_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
