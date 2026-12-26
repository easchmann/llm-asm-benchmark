.section .text
.globl heat3d

heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %r14  # r14 = A
    mov %rcx, %r15  # r15 = B
    
    mov %r13, %r8
    imul %r13, %r8  # r8 = n*n
    
    movsd .L_coeff(%rip), %xmm6  # xmm6 = 0.125
    
    xor %r9, %r9    # timestep counter

.L_tstep:
    cmp %r12, %r9
    jge .L_done
    
    # Phase 1: B = A + 0.125*(D_i A + D_j A + D_k A)
    mov $1, %r10
.L_i1:
    lea -1(%r13), %rax
    cmp %rax, %r10
    jge .L_i1_end
    mov $1, %r11
.L_j1:
    cmp %rax, %r11
    jge .L_j1_end
    mov $1, %rbx
.L_k1:
    cmp %rax, %rbx
    jge .L_k1_end
    
    # index = i*n*n + j*n + k
    mov %r10, %rcx
    imul %r8, %rcx
    mov %r11, %rdx
    imul %r13, %rdx
    add %rdx, %rcx
    add %rbx, %rcx
    
    movsd (%r14,%rcx,8), %xmm0  # A[i,j,k]
    
    # D_i = A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k]
    mov %rcx, %rdx
    add %r8, %rdx
    movsd (%r14,%rdx,8), %xmm1
    mov %rcx, %rdx
    sub %r8, %rdx
    movsd (%r14,%rdx,8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm1
    
    # D_j = A[i,j+1,k] + A[i,j-1,k] - 2*A[i,j,k]
    mov %rcx, %rdx
    add %r13, %rdx
    movsd (%r14,%rdx,8), %xmm2
    mov %rcx, %rdx
    sub %r13, %rdx
    movsd (%r14,%rdx,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    # D_k = A[i,j,k+1] + A[i,j,k-1] - 2*A[i,j,k]
    mov %rcx, %rdx
    add $1, %rdx
    movsd (%r14,%rdx,8), %xmm3
    mov %rcx, %rdx
    sub $1, %rdx
    movsd (%r14,%rdx,8), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    
    # sum = D_i + D_j + D_k
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # B = A + 0.125 * sum
    movsd %xmm1, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%rcx,8)
    
    inc %rbx
    jmp .L_k1
.L_k1_end:
    inc %r11
    jmp .L_j1
.L_j1_end:
    inc %r10
    jmp .L_i1
.L_i1_end:
    
    # Phase 2: A = B + 0.125*(D_i B + D_j B + D_k B)
    mov $1, %r10
.L_i2:
    lea -1(%r13), %rax
    cmp %rax, %r10
    jge .L_i2_end
    mov $1, %r11
.L_j2:
    cmp %rax, %r11
    jge .L_j2_end
    mov $1, %rbx
.L_k2:
    cmp %rax, %rbx
    jge .L_k2_end
    
    mov %r10, %rcx
    imul %r8, %rcx
    mov %r11, %rdx
    imul %r13, %rdx
    add %rdx, %rcx
    add %rbx, %rcx
    
    movsd (%r15,%rcx,8), %xmm0  # B[i,j,k]
    
    # D_i
    mov %rcx, %rdx
    add %r8, %rdx
    movsd (%r15,%rdx,8), %xmm1
    mov %rcx, %rdx
    sub %r8, %rdx
    movsd (%r15,%rdx,8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm1
    
    # D_j
    mov %rcx, %rdx
    add %r13, %rdx
    movsd (%r15,%rdx,8), %xmm2
    mov %rcx, %rdx
    sub %r13, %rdx
    movsd (%r15,%rdx,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    # D_k
    mov %rcx, %rdx
    add $1, %rdx
    movsd (%r15,%rdx,8), %xmm3
    mov %rcx, %rdx
    sub $1, %rdx
    movsd (%r15,%rdx,8), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    movsd %xmm1, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r14,%rcx,8)
    
    inc %rbx
    jmp .L_k2
.L_k2_end:
    inc %r11
    jmp .L_j2
.L_j2_end:
    inc %r10
    jmp .L_i2
.L_i2_end:
    
    inc %r9
    jmp .L_tstep
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .data
.L_coeff:
    .double 0.125
