.globl gemm
gemm:
    push %rbx
    push %r12
    push %r13
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = C, r8 = A, r9 = B
    # stack: rsp+32 = alpha, rsp+40 = beta
    
    # Load alpha and beta from stack
    movsd 32(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    
    # Check if ni <= 0
    cmp $0, %rdi
    jle .L_done
    
    xor %r10, %r10          # i = 0
    
.L_i_loop:
    cmp %r10, %rdi          # if (i >= ni)
    jge .L_done
    
    # Compute C_row = &C[i*nj]
    mov %r10, %r12
    imul %rsi, %r12         # r12 = i * nj
    lea (%rcx, %r12, 8), %r12  # r12 = rcx + r12*8
    
    # Compute A_row = &A[i*nk]
    mov %r10, %r13
    imul %rdx, %r13         # r13 = i * nk
    lea (%r8, %r13, 8), %r13   # r13 = r8 + r13*8
    
    # Scale C[i*nj:i*nj+nj] by beta
    xor %r11, %r11          # j = 0
    
.L_scale_j:
    cmp %r11, %rsi          # if (j >= nj)
    jge .L_scale_done
    
    vmovsd (%r12, %r11, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r12, %r11, 8)
    inc %r11
    jmp .L_scale_j
    
.L_scale_done:
    # k loop: accumulate alpha * A * B
    xor %rbx, %rbx          # k = 0
    
.L_k_loop:
    cmp %rbx, %rdx          # if (k >= nk)
    jge .L_k_done
    
    # Load and scale A[i*nk + k]
    vmovsd (%r13, %rbx, 8), %xmm2  # xmm2 = A[i*nk + k]
    vmulsd %xmm0, %xmm2, %xmm2     # xmm2 = alpha * A[i*nk + k]
    
    # j loop: process each column
    xor %r11, %r11          # j = 0
    
.L_j_loop:
    cmp %r11, %rsi          # if (j >= nj)
    jge .L_j_done
    
    # Compute offset for B[k*nj + j]
    mov %rbx, %rax
    imul %rsi, %rax         # rax = k * nj
    add %r11, %rax          # rax = k * nj + j
    
    # C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    vmovsd (%r9, %rax, 8), %xmm3   # xmm3 = B[k*nj + j]
    vmulsd %xmm2, %xmm3, %xmm3     # xmm3 = (alpha*A[i*nk+k]) * B[k*nj+j]
    vmovsd (%r12, %r11, 8), %xmm4  # xmm4 = C[i*nj + j]
    vaddsd %xmm3, %xmm4, %xmm4     # xmm4 = xmm4 + xmm3
    vmovsd %xmm4, (%r12, %r11, 8)  # store back to C[i*nj + j]
    
    inc %r11
    jmp .L_j_loop
    
.L_j_done:
    inc %rbx
    jmp .L_k_loop
    
.L_k_done:
    inc %r10
    jmp .L_i_loop
    
.L_done:
    pop %r13
    pop %r12
    pop %rbx
    ret
