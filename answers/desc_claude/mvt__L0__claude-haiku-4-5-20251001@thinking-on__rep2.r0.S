.globl mvt

mvt:
    # Arguments (System V x86-64 calling convention):
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    push %rbx
    push %r12
    
    # First loop: x1 += A * y_1
    xor %rbx, %rbx           # i = 0
    
.L1_i:
    cmp %rdi, %rbx           # if i >= n
    jge .L1_end
    
    movsd (%rsi, %rbx, 8), %xmm0   # xmm0 = x1[i]
    xorpd %xmm1, %xmm1       # xmm1 = 0.0 (sum)
    
    xor %r12, %r12           # j = 0
    
.L1_j:
    cmp %rdi, %r12           # if j >= n
    jge .L1_j_end
    
    # Calculate A[i*n + j]
    mov %rbx, %rax           # rax = i
    imul %rdi, %rax          # rax = i*n
    add %r12, %rax           # rax = i*n + j
    
    # xmm1 += A[i*n + j] * y_1[j]
    movsd (%r9, %rax, 8), %xmm2    # xmm2 = A[i*n + j]
    mulsd (%rcx, %r12, 8), %xmm2   # xmm2 *= y_1[j]
    addsd %xmm2, %xmm1             # xmm1 += xmm2
    
    inc %r12                 # j++
    jmp .L1_j
    
.L1_j_end:
    addsd %xmm1, %xmm0       # xmm0 = x1[i] + sum
    movsd %xmm0, (%rsi, %rbx, 8)   # store x1[i]
    
    inc %rbx                 # i++
    jmp .L1_i
    
.L1_end:
    
    # Second loop: x2 += A^T * y_2
    xor %rbx, %rbx           # i = 0
    
.L2_i:
    cmp %rdi, %rbx           # if i >= n
    jge .L2_end
    
    movsd (%rdx, %rbx, 8), %xmm0   # xmm0 = x2[i]
    xorpd %xmm1, %xmm1       # xmm1 = 0.0 (sum)
    
    xor %r12, %r12           # j = 0
    
.L2_j:
    cmp %rdi, %r12           # if j >= n
    jge .L2_j_end
    
    # Calculate A[j*n + i]
    mov %r12, %rax           # rax = j
    imul %rdi, %rax          # rax = j*n
    add %rbx, %rax           # rax = j*n + i
    
    # xmm1 += A[j*n + i] * y_2[j]
    movsd (%r9, %rax, 8), %xmm2    # xmm2 = A[j*n + i]
    mulsd (%r8, %r12, 8), %xmm2    # xmm2 *= y_2[j]
    addsd %xmm2, %xmm1             # xmm1 += xmm2
    
    inc %r12                 # j++
    jmp .L2_j
    
.L2_j_end:
    addsd %xmm1, %xmm0       # xmm0 = x2[i] + sum
    movsd %xmm0, (%rdx, %rbx, 8)   # store x2[i]
    
    inc %rbx                 # i++
    jmp .L2_i
    
.L2_end:
    
    pop %r12
    pop %rbx
    ret
