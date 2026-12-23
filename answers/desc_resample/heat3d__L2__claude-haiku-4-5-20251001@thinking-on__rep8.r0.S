.text
.globl heat3d

heat3d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Precompute n*n in r8
    mov %rsi, %r8
    imul %rsi, %r8
    
    # Load constants
    movsd .LC_0_125(%rip), %xmm0  # 0.125
    movsd .LC_2_0(%rip), %xmm1    # 2.0
    
    # r9 = tstep counter
    xor %r9, %r9
    
loop_tsteps:
    cmp %rdi, %r9
    jge done_tsteps
    
    # Update B from A
    mov $1, %r10            # i = 1
loop_i_b:
    mov %rsi, %r11
    sub $2, %r11            # r11 = n-2
    cmp %r11, %r10
    jg done_i_b
    
    mov $1, %r12            # j = 1
loop_j_b:
    cmp %r11, %r12
    jg done_j_b
    
    mov $1, %r13            # k = 1
loop_k_b:
    cmp %r11, %r13
    jg done_k_b
    
    # Calculate index: (i*n + j)*n + k in r14
    mov %r10, %r14
    imul %rsi, %r14
    add %r12, %r14
    imul %rsi, %r14
    add %r13, %r14
    
    # Compute D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movsd (%rdx, %r14, 8), %xmm3           # A[i,j,k]
    lea (%r14, %r8, 1), %r15               # index + n*n
    movsd (%rdx, %r15, 8), %xmm4           # A[i+1,j,k]
    mov %r14, %r15
    sub %r8, %r15                          # index - n*n
    movsd (%rdx, %r15, 8), %xmm5           # A[i-1,j,k]
    addsd %xmm5, %xmm4
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm4                     # xmm4 = D_i
    
    # Compute D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movsd (%rdx, %r14, 8), %xmm3           # A[i,j,k]
    lea (%r14, %rsi, 1), %r15              # index + n
    movsd (%rdx, %r15, 8), %xmm6           # A[i,j+1,k]
    mov %r14, %r15
    sub %rsi, %r15                         # index - n
    movsd (%rdx, %r15, 8), %xmm5           # A[i,j-1,k]
    addsd %xmm5, %xmm6
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm6                     # xmm6 = D_j
    
    # Compute D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movsd (%rdx, %r14, 8), %xmm3           # A[i,j,k]
    lea 1(%r14), %r15                      # index + 1
    movsd (%rdx, %r15, 8), %xmm7           # A[i,j,k+1]
    lea -1(%r14), %r15                     # index - 1
    movsd (%rdx, %r15, 8), %xmm5           # A[i,j,k-1]
    addsd %xmm5, %xmm7
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm7                     # xmm7 = D_k
    
    # Sum divergences and multiply by 0.125
    addsd %xmm6, %xmm4
    addsd %xmm7, %xmm4
    mulsd %xmm0, %xmm4
    
    # B[i,j,k] = A[i,j,k] + 0.125 * (D_i + D_j + D_k)
    movsd (%rdx, %r14, 8), %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx, %r14, 8)
    
    inc %r13
    jmp loop_k_b
    
done_k_b:
    inc %r12
    jmp loop_j_b
    
done_j_b:
    inc %r10
    jmp loop_i_b
    
done_i_b:
    # Update A from B (same stencil with roles reversed)
    mov $1, %r10            # i = 1
loop_i_a:
    mov %rsi, %r11
    sub $2, %r11
    cmp %r11, %r10
    jg done_i_a
    
    mov $1, %r12            # j = 1
loop_j_a:
    cmp %r11, %r12
    jg done_j_a
    
    mov $1, %r13            # k = 1
loop_k_a:
    cmp %r11, %r13
    jg done_k_a
    
    # Calculate index: (i*n + j)*n + k in r14
    mov %r10, %r14
    imul %rsi, %r14
    add %r12, %r14
    imul %rsi, %r14
    add %r13, %r14
    
    # Compute D_i from B
    movsd (%rcx, %r14, 8), %xmm3
    lea (%r14, %r8, 1), %r15
    movsd (%rcx, %r15, 8), %xmm4
    mov %r14, %r15
    sub %r8, %r15
    movsd (%rcx, %r15, 8), %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm4
    
    # Compute D_j from B
    movsd (%rcx, %r14, 8), %xmm3
    lea (%r14, %rsi, 1), %r15
    movsd (%rcx, %r15, 8), %xmm6
    mov %r14, %r15
    sub %rsi, %r15
    movsd (%rcx, %r15, 8), %xmm5
    addsd %xmm5, %xmm6
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm6
    
    # Compute D_k from B
    movsd (%rcx, %r14, 8), %xmm3
    lea 1(%r14), %r15
    movsd (%rcx, %r15, 8), %xmm7
    lea -1(%r14), %r15
    movsd (%rcx, %r15, 8), %xmm5
    addsd %xmm5, %xmm7
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm7
    
    # Sum and update A
    addsd %xmm6, %xmm4
    addsd %xmm7, %xmm4
    mulsd %xmm0, %xmm4
    
    # A[i,j,k] = B[i,j,k] + 0.125 * (D_i + D_j + D_k)
    movsd (%rcx, %r14, 8), %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdx, %r14, 8)
    
    inc %r13
    jmp loop_k_a
    
done_k_a:
    inc %r12
    jmp loop_j_a
    
done_j_a:
    inc %r10
    jmp loop_i_a
    
done_i_a:
    inc %r9
    jmp loop_tsteps
    
done_tsteps:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.section .rodata
.LC_0_125:
    .double 0.125
.LC_2_0:
    .double 2.0
