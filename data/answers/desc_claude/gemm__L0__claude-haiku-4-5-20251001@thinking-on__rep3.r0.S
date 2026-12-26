.globl gemm
.type gemm, @function
gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    
    push r12
    push r13
    push r14
    
    xor rax, rax        # i = 0
    
.loop_i:
    cmp rax, rdi        # if (i >= ni)
    jge .end
    
    # Scale row i of C by beta
    xor r10, r10        # j = 0
    
.scale_loop:
    cmp r10, rsi        # if (j >= nj)
    jge .scale_done
    
    mov r11, rax
    imul r11, rsi       # r11 = i * nj
    add r11, r10        # r11 = i * nj + j
    
    movsd xmm2, [rcx + r11*8]   # xmm2 = C[i*nj+j]
    mulsd xmm2, xmm1            # xmm2 *= beta
    movsd [rcx + r11*8], xmm2   # C[i*nj+j] = xmm2
    
    inc r10
    jmp .scale_loop
    
.scale_done:
    # Multiply-accumulate
    xor r12, r12        # k = 0
    
.k_loop:
    cmp r12, rdx        # if (k >= nk)
    jge .k_done
    
    xor r10, r10        # j = 0
    
.j_loop:
    cmp r10, rsi        # if (j >= nj)
    jge .j_done
    
    # Compute indices
    mov r11, rax
    imul r11, rdx       # r11 = i * nk
    add r11, r12        # r11 = i * nk + k (index for A)
    
    mov r13, r12
    imul r13, rsi       # r13 = k * nj
    add r13, r10        # r13 = k * nj + j (index for B)
    
    mov r14, rax
    imul r14, rsi       # r14 = i * nj
    add r14, r10        # r14 = i * nj + j (index for C)
    
    # Load values
    movsd xmm2, [r8 + r11*8]    # xmm2 = A[i*nk+k]
    movsd xmm3, [r9 + r13*8]    # xmm3 = B[k*nj+j]
    movsd xmm4, [rcx + r14*8]   # xmm4 = C[i*nj+j]
    
    # Compute: C[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd xmm2, xmm0           # xmm2 *= alpha
    mulsd xmm2, xmm3           # xmm2 *= B[k*nj+j]
    addsd xmm4, xmm2           # xmm4 += xmm2
    
    movsd [rcx + r14*8], xmm4  # C[i*nj+j] = xmm4
    
    inc r10
    jmp .j_loop
    
.j_done:
    inc r12
    jmp .k_loop
    
.k_done:
    inc rax
    jmp .loop_i
    
.end:
    pop r14
    pop r13
    pop r12
    ret
