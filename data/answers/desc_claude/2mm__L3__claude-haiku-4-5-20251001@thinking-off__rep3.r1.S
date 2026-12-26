.globl mm2

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # r8 = tmp pointer
    # r9 = A pointer
    # stack+8 = B pointer
    # stack+16 = C pointer
    # stack+24 = D pointer
    
    pushq rbp
    movq rsp, rbp
    subq $64, rsp
    
    # Save registers
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    
    # Load arguments from stack
    movq 8(%rbp), r10       # B pointer
    movq 16(%rbp), r11      # C pointer
    movq 24(%rbp), r12      # D pointer
    
    # Save alpha and beta on stack
    movsd xmm0, (%rsp)      # alpha at rsp+0
    movsd xmm1, 8(%rsp)     # beta at rsp+8
    
    # First phase: tmp = alpha * A * B
    # tmp is ni x nj matrix
    
    xorq r15, r15           # i = 0
.loop_i:
    cmpq rdi, r15
    jge .done_ab
    
    xorq r8, r8             # j = 0
.loop_j:
    cmpq rsi, r8
    jge .next_i
    
    # Compute tmp[i*nj + j] = alpha * (A[i,0]*B[0,j] + A[i,1]*B[1,j] + ... + A[i,nk-1]*B[nk-1,j])
    movsd (%rsp), xmm0      # alpha
    xorpd xmm2, xmm2       # sum = 0.0
    
    xorq r9, r9             # k = 0
.loop_k:
    cmpq rdx, r9
    jge .end_k
    
    # A[i*nk + k]
    movq r15, rax
    imulq rdx, rax
    addq r9, rax
    movsd (%r8, rax, 8), xmm3
    
    # B[k*nj + j]
    movq r9, rax
    imulq rsi, rax
    addq r8, rax
    movsd (%r10, rax, 8), xmm4
    
    mulsd xmm4, xmm3
    addsd xmm3, xmm2
    
    incq r9
    jmp .loop_k
    
.end_k:
    # tmp[i*nj + j] = alpha * sum
    mulsd xmm0, xmm2
    movq r15, rax
    imulq rsi, rax
    addq r8, rax
    movsd xmm2, (%r8, rax, 8)
    
    incq r8
    jmp .loop_j
    
.next_i:
    incq r15
    jmp .loop_i
    
.done_ab:
    # Second phase: D = beta * D + tmp * C
    # D is ni x nl matrix
    
    xorq r15, r15           # i = 0
.loop_i2:
    cmpq rdi, r15
    jge .done_all
    
    xorq r8, r8             # l = 0
.loop_l:
    cmpq rcx, r8
    jge .next_i2
    
    # D[i*nl + l] = beta * D[i*nl + l] + (tmp[i,0]*C[0,l] + tmp[i,1]*C[1,l] + ... + tmp[i,nj-1]*C[nj-1,l])
    
    # Load current D[i*nl + l]
    movq r15, rax
    imulq rcx, rax
    addq r8, rax
    movsd (%r12, rax, 8), xmm0
    
    # Scale by beta
    movsd 8(%rsp), xmm1
    mulsd xmm1, xmm0
    
    # Compute tmp * C part
    xorpd xmm2, xmm2       # sum = 0.0
    
    xorq r9, r9             # j = 0
.loop_j2:
    cmpq rsi, r9
    jge .end_j2
    
    # tmp[i*nj + j]
    movq r15, rax
    imulq rsi, rax
    addq r9, rax
    movsd (%r8, rax, 8), xmm3
    
    # C[j*nl + l]
    movq r9, rax
    imulq rcx, rax
    addq r8, rax
    movsd (%r11, rax, 8), xmm4
    
    mulsd xmm4, xmm3
    addsd xmm3, xmm2
    
    incq r9
    jmp .loop_j2
    
.end_j2:
    # D[i*nl + l] = beta*D[i*nl + l] + sum
    addsd xmm2, xmm0
    movq r15, rax
    imulq rcx, rax
    addq r8, rax
    movsd xmm0, (%r12, rax, 8)
    
    incq r8
    jmp .loop_l
    
.next_i2:
    incq r15
    jmp .loop_i2
    
.done_all:
    # Restore registers
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    
    movq rbp, rsp
    popq rbp
    ret
