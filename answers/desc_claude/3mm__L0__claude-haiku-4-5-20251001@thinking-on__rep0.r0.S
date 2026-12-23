.section .text
.globl mm3
mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Cache parameters and matrix pointers
    mov %rdi, %r10       # r10 = ni
    mov %rsi, %r11       # r11 = nj
    mov %rdx, %r12       # r12 = nk
    mov %rcx, %r13       # r13 = nl
    mov %r8, %r14        # r14 = nm
    mov %r9, %r15        # r15 = E
    
    mov 48(%rsp), %rax   # rax = A
    mov 56(%rsp), %rbx   # rbx = B
    
    # First matrix multiplication: E = A * B
    xor %rdi, %rdi       # i = 0
loop1_i:
    cmp %rdi, %r10       # i < ni?
    jge end1
    
    xor %rsi, %rsi       # j = 0
loop1_j:
    cmp %rsi, %r11       # j < nj?
    jge loop1_i_next
    
    xorpd %xmm1, %xmm1   # sum = 0.0
    
    xor %rcx, %rcx       # k = 0
loop1_k:
    cmp %rcx, %r12       # k < nk?
    jge loop1_k_end
    
    mov %rdi, %rdx       # rdx = i
    imul %r12, %rdx      # rdx = i*nk
    add %rcx, %rdx       # rdx = i*nk + k
    movsd (%rax, %rdx, 8), %xmm2  # xmm2 = A[i*nk + k]
    
    mov %rcx, %rdx       # rdx = k
    imul %r11, %rdx      # rdx = k*nj
    add %rsi, %rdx       # rdx = k*nj + j
    movsd (%rbx, %rdx, 8), %xmm3  # xmm3 = B[k*nj + j]
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rcx
    jmp loop1_k
    
loop1_k_end:
    mov %rdi, %rdx       # rdx = i
    imul %r11, %rdx      # rdx = i*nj
    add %rsi, %rdx       # rdx = i*nj + j
    movsd %xmm1, (%r15, %rdx, 8)  # E[i*nj + j] = sum
    
    inc %rsi
    jmp loop1_j
    
loop1_i_next:
    inc %rdi
    jmp loop1_i
    
end1:
    # Second matrix multiplication: F = C * D
    mov 72(%rsp), %rax   # rax = C
    mov 80(%rsp), %rbx   # rbx = D
    mov 64(%rsp), %r9    # r9 = F
    
    xor %rdi, %rdi       # i = 0
loop2_i:
    cmp %rdi, %r11       # i < nj?
    jge end2
    
    xor %rsi, %rsi       # j = 0
loop2_j:
    cmp %rsi, %r13       # j < nl?
    jge loop2_i_next
    
    xorpd %xmm1, %xmm1   # sum = 0.0
    
    xor %rcx, %rcx       # k = 0
loop2_k:
    cmp %rcx, %r14       # k < nm?
    jge loop2_k_end
    
    mov %rdi, %rdx       # rdx = i
    imul %r14, %rdx      # rdx = i*nm
    add %rcx, %rdx       # rdx = i*nm + k
    movsd (%rax, %rdx, 8), %xmm2  # xmm2 = C[i*nm + k]
    
    mov %rcx, %rdx       # rdx = k
    imul %r13, %rdx      # rdx = k*nl
    add %rsi, %rdx       # rdx = k*nl + j
    movsd (%rbx, %rdx, 8), %xmm3  # xmm3 = D[k*nl + j]
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rcx
    jmp loop2_k
    
loop2_k_end:
    mov %rdi, %rdx       # rdx = i
    imul %r13, %rdx      # rdx = i*nl
    add %rsi, %rdx       # rdx = i*nl + j
    movsd %xmm1, (%r9, %rdx, 8)   # F[i*nl + j] = sum
    
    inc %rsi
    jmp loop2_j
    
loop2_i_next:
    inc %rdi
    jmp loop2_i
    
end2:
    # Third matrix multiplication: G = E * F
    mov 88(%rsp), %rbx   # rbx = G
    
    xor %rdi, %rdi       # i = 0
loop3_i:
    cmp %rdi, %r10       # i < ni?
    jge end3
    
    xor %rsi, %rsi       # j = 0
loop3_j:
    cmp %rsi, %r13       # j < nl?
    jge loop3_i_next
    
    xorpd %xmm1, %xmm1   # sum = 0.0
    
    xor %rcx, %rcx       # k = 0
loop3_k:
    cmp %rcx, %r11       # k < nj?
    jge loop3_k_end
    
    mov %rdi, %rdx       # rdx = i
    imul %r11, %rdx      # rdx = i*nj
    add %rcx, %rdx       # rdx = i*nj + k
    movsd (%r15, %rdx, 8), %xmm2  # xmm2 = E[i*nj + k]
    
    mov %rcx, %rdx       # rdx = k
    imul %r13, %rdx      # rdx = k*nl
    add %rsi, %rdx       # rdx = k*nl + j
    movsd (%r9, %rdx, 8), %xmm3   # xmm3 = F[k*nl + j]
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rcx
    jmp loop3_k
    
loop3_k_end:
    mov %rdi, %rdx       # rdx = i
    imul %r13, %rdx      # rdx = i*nl
    add %rsi, %rdx       # rdx = i*nl + j
    movsd %xmm1, (%rbx, %rdx, 8)  # G[i*nl + j] = sum
    
    inc %rsi
    jmp loop3_j
    
loop3_i_next:
    inc %rdi
    jmp loop3_i
    
end3:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
