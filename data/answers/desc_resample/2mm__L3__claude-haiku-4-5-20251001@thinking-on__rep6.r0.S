.text
.globl mm2

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # [rbp+16] = B
    # [rbp+24] = C
    # [rbp+32] = D
    
    push rbp
    mov %rsp, %rbp
    
    # Load pointer arguments from stack
    mov 16(%rbp), %r10      # B
    mov 24(%rbp), %r11      # C
    mov 32(%rbp), %r12      # D
    
    # Save callee-saved registers
    push %rbx
    push %r13
    push %r14
    push %r15
    
    # Phase 1: compute tmp = alpha * A * B
    xor %r13, %r13          # i = 0
    
1:
    cmp %rdi, %r13
    jge 2f
    
    xor %r14, %r14          # j = 0
    
3:
    cmp %rsi, %r14
    jge 4f
    
    pxor %xmm2, %xmm2       # sum = 0.0
    xor %r15, %r15          # k = 0
    
5:
    cmp %rdx, %r15
    jge 6f
    
    # Load A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    imul $8, %rax
    movsd (%r9,%rax), %xmm3
    
    # Load B[k*nj + j]
    mov %r15, %rbx
    imul %rsi, %rbx
    add %r14, %rbx
    imul $8, %rbx
    movsd (%r10,%rbx), %xmm4
    
    # sum += A[i*nk + k] * B[k*nj + j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp 5b
    
6:
    # tmp[i*nj + j] = alpha * sum
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    imul $8, %rax
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r8,%rax)
    
    inc %r14
    jmp 3b
    
4:
    inc %r13
    jmp 1b
    
2:
    # Phase 2: compute D = beta * D + tmp * C
    xor %r13, %r13          # i = 0
    
7:
    cmp %rdi, %r13
    jge 8f
    
    xor %r14, %r14          # l = 0
    
9:
    cmp %rcx, %r14
    jge 10f
    
    # d_val = beta * D[i*nl + l]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    imul $8, %rax
    movsd (%r12,%rax), %xmm2
    mulsd %xmm1, %xmm2
    
    xor %r15, %r15          # j = 0
    
11:
    cmp %rsi, %r15
    jge 12f
    
    # Load tmp[i*nj + j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    imul $8, %rax
    movsd (%r8,%rax), %xmm3
    
    # Load C[j*nl + l]
    mov %r15, %rbx
    imul %rcx, %rbx
    add %r14, %rbx
    imul $8, %rbx
    movsd (%r11,%rbx), %xmm4
    
    # d_val += tmp[i*nj + j] * C[j*nl + l]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp 11b
    
12:
    # D[i*nl + l] = d_val
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    imul $8, %rax
    movsd %xmm2, (%r12,%rax)
    
    inc %r14
    jmp 9b
    
10:
    inc %r13
    jmp 7b
    
8:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    
    pop %rbp
    ret
