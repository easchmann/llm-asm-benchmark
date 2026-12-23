.globl heat3d
.text

heat3d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Compute n*n for neighbor offset calculations
    mov %rsi, %rax
    imul %rsi, %rax
    mov %rax, %r8                # r8 = n*n
    
    # Load constant 0.125
    movsd .LC0(%rip), %xmm15
    
    # Main time step loop
    xor %r9, %r9                 # r9 = step counter
    
time_loop:
    cmp %rdi, %r9
    jge time_done
    
    # First half-step: B = A + 0.125 * (D_i A + D_j A + D_k A)
    mov %rdx, %r12               # r12 = source (A)
    mov %rcx, %r13               # r13 = destination (B)
    
    mov $1, %r10                 # i = 1
i_loop_1:
    lea -2(%rsi), %rax
    cmp %rax, %r10
    jg i_loop_1_done
    
    mov $1, %r11                 # j = 1
j_loop_1:
    lea -2(%rsi), %rax
    cmp %rax, %r11
    jg j_loop_1_done
    
    mov $1, %r14                 # k = 1
k_loop_1:
    lea -2(%rsi), %rax
    cmp %rax, %r14
    jg k_loop_1_done
    
    # Compute index = (i*n + j)*n + k
    mov %r10, %r15
    imul %rsi, %r15
    add %r11, %r15
    imul %rsi, %r15
    add %r14, %r15
    
    # Load src[i,j,k]
    movsd (%r12,%r15,8), %xmm0
    
    # Compute D_i = src[i+1,j,k] - 2*src[i,j,k] + src[i-1,j,k]
    mov %r15, %rax
    add %r8, %rax
    movsd (%r12,%rax,8), %xmm1  # src[i+1,j,k]
    mov %r15, %rax
    sub %r8, %rax
    movsd (%r12,%rax,8), %xmm2  # src[i-1,j,k]
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3          # 2*src[i,j,k]
    subsd %xmm3, %xmm1
    movsd %xmm1, %xmm3          # xmm3 = D_i
    
    # Compute D_j = src[i,j+1,k] - 2*src[i,j,k] + src[i,j-1,k]
    mov %r15, %rax
    add %rsi, %rax
    movsd (%r12,%rax,8), %xmm1  # src[i,j+1,k]
    mov %r15, %rax
    sub %rsi, %rax
    movsd (%r12,%rax,8), %xmm2  # src[i,j-1,k]
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm1
    movsd %xmm1, %xmm4          # xmm4 = D_j
    
    # Compute D_k = src[i,j,k+1] - 2*src[i,j,k] + src[i,j,k-1]
    mov %r15, %rax
    add $1, %rax
    movsd (%r12,%rax,8), %xmm1  # src[i,j,k+1]
    mov %r15, %rax
    sub $1, %rax
    movsd (%r12,%rax,8), %xmm2  # src[i,j,k-1]
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm5
    addsd %xmm5, %xmm5
    subsd %xmm5, %xmm1
    movsd %xmm1, %xmm5          # xmm5 = D_k
    
    # Combine: result = src + 0.125 * (D_i + D_j + D_k)
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd %xmm15, %xmm3
    addsd %xmm0, %xmm3
    
    movsd %xmm3, (%r13,%r15,8)
    
    inc %r14
    jmp k_loop_1
    
k_loop_1_done:
    inc %r11
    jmp j_loop_1
    
j_loop_1_done:
    inc %r10
    jmp i_loop_1
    
i_loop_1_done:
    
    # Second half-step: A = B + 0.125 * (D_i B + D_j B + D_k B)
    mov %rcx, %r12               # r12 = source (B)
    mov %rdx, %r13               # r13 = destination (A)
    
    mov $1, %r10
i_loop_2:
    lea -2(%rsi), %rax
    cmp %rax, %r10
    jg i_loop_2_done
    
    mov $1, %r11
j_loop_2:
    lea -2(%rsi), %rax
    cmp %rax, %r11
    jg j_loop_2_done
    
    mov $1, %r14
k_loop_2:
    lea -2(%rsi), %rax
    cmp %rax, %r14
    jg k_loop_2_done
    
    mov %r10, %r15
    imul %rsi, %r15
    add %r11, %r15
    imul %rsi, %r15
    add %r14, %r15
    
    movsd (%r12,%r15,8), %xmm0
    
    # D_i
    mov %r15, %rax
    add %r8, %rax
    movsd (%r12,%rax,8), %xmm1
    mov %r15, %rax
    sub %r8, %rax
    movsd (%r12,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm1, %xmm3
    
    # D_j
    mov %r15, %rax
    add %rsi, %rax
    movsd (%r12,%rax,8), %xmm1
    mov %r15, %rax
    sub %rsi, %rax
    movsd (%r12,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm1
    movsd %xmm1, %xmm4
    
    # D_k
    mov %r15, %rax
    add $1, %rax
    movsd (%r12,%rax,8), %xmm1
    mov %r15, %rax
    sub $1, %rax
    movsd (%r12,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm5
    addsd %xmm5, %xmm5
    subsd %xmm5, %xmm1
    movsd %xmm1, %xmm5
    
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd %xmm15, %xmm3
    addsd %xmm0, %xmm3
    
    movsd %xmm3, (%r13,%r15,8)
    
    inc %r14
    jmp k_loop_2
    
k_loop_2_done:
    inc %r11
    jmp j_loop_2
    
j_loop_2_done:
    inc %r10
    jmp i_loop_2
    
i_loop_2_done:
    
    inc %r9
    jmp time_loop
    
time_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .data
.LC0:
    .double 0.125
