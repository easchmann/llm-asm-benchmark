.section .rodata
.align 8
const_2:    .double 2.0
const_0125: .double 0.125

.text
.globl heat3d

heat3d:
    push %rbx
    push %r12
    push %r13
    push %r14
    
    test %rdi, %rdi
    jz .Ldone
    
.Ltime_loop:
    # First half: B = A + 0.125 * (D_i A + D_j A + D_k A)
    
    mov $1, %r8         # i = 1
.Li_loop_1:
    lea -2(%rsi), %r9   # r9 = n - 2
    cmp %r9, %r8
    jg .Li_loop_1_end
    
    mov $1, %r10        # j = 1
.Lj_loop_1:
    lea -2(%rsi), %r11
    cmp %r11, %r10
    jg .Lj_loop_1_end
    
    mov $1, %r12        # k = 1
.Lk_loop_1:
    lea -2(%rsi), %r13
    cmp %r13, %r12
    jg .Lk_loop_1_end
    
    # Compute index (i,j,k): (i*n+j)*n+k
    mov %r8, %rax       # i
    imul %rsi, %rax     # i*n
    add %r10, %rax      # i*n+j
    imul %rsi, %rax     # (i*n+j)*n
    add %r12, %rax      # (i*n+j)*n+k
    mov %rax, %r14      # r14 = index
    
    # Load A[i,j,k]
    movsd (%rdx, %r14, 8), %xmm0
    movsd %xmm0, %xmm7  # xmm7 = A[i,j,k]
    
    # Compute n*n for stride in i
    mov %rsi, %rbx
    imul %rsi, %rbx     # rbx = n*n
    
    # D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov %r14, %r13
    add %rbx, %r13
    movsd (%rdx, %r13, 8), %xmm1
    mov %r14, %r13
    sub %rbx, %r13
    movsd (%rdx, %r13, 8), %xmm2
    addsd %xmm2, %xmm1
    movsd const_2(%rip), %xmm0
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm1  # xmm1 = D_i A
    
    # D_j A = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov %r14, %r13
    add %rsi, %r13
    movsd (%rdx, %r13, 8), %xmm2
    mov %r14, %r13
    sub %rsi, %r13
    movsd (%rdx, %r13, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd const_2(%rip), %xmm0
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm2  # xmm2 = D_j A
    
    # D_k A = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov %r14, %r13
    add $1, %r13
    movsd (%rdx, %r13, 8), %xmm3
    mov %r14, %r13
    sub $1, %r13
    movsd (%rdx, %r13, 8), %xmm4
    addsd %xmm4, %xmm3
    movsd const_2(%rip), %xmm0
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm3  # xmm3 = D_k A
    
    # Sum deltas
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # Multiply by 0.125 and add A[i,j,k]
    movsd const_0125(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm7, %xmm0
    addsd %xmm1, %xmm0
    
    # Store B[i,j,k]
    movsd %xmm0, (%rcx, %r14, 8)
    
    inc %r12
    jmp .Lk_loop_1
    
.Lk_loop_1_end:
    inc %r10
    jmp .Lj_loop_1
.Lj_loop_1_end:
    inc %r8
    jmp .Li_loop_1
.Li_loop_1_end:
    
    # Second half: A = B + 0.125 * (D_i B + D_j B + D_k B)
    mov $1, %r8
.Li_loop_2:
    lea -2(%rsi), %r9
    cmp %r9, %r8
    jg .Li_loop_2_end
    
    mov $1, %r10
.Lj_loop_2:
    lea -2(%rsi), %r11
    cmp %r11, %r10
    jg .Lj_loop_2_end
    
    mov $1, %r12
.Lk_loop_2:
    lea -2(%rsi), %r13
    cmp %r13, %r12
    jg .Lk_loop_2_end
    
    # Compute index
    mov %r8, %rax
    imul %rsi, %rax
    add %r10, %rax
    imul %rsi, %rax
    add %r12, %rax
    mov %rax, %r14
    
    # Load B[i,j,k]
    movsd (%rcx, %r14, 8), %xmm0
    movsd %xmm0, %xmm7
    
    mov %rsi, %rbx
    imul %rsi, %rbx
    
    # D_i B
    mov %r14, %r13
    add %rbx, %r13
    movsd (%rcx, %r13, 8), %xmm1
    mov %r14, %r13
    sub %rbx, %r13
    movsd (%rcx, %r13, 8), %xmm2
    addsd %xmm2, %xmm1
    movsd const_2(%rip), %xmm0
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm1
    
    # D_j B
    mov %r14, %r13
    add %rsi, %r13
    movsd (%rcx, %r13, 8), %xmm2
    mov %r14, %r13
    sub %rsi, %r13
    movsd (%rcx, %r13, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd const_2(%rip), %xmm0
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm2
    
    # D_k B
    mov %r14, %r13
    add $1, %r13
    movsd (%rcx, %r13, 8), %xmm3
    mov %r14, %r13
    sub $1, %r13
    movsd (%rcx, %r13, 8), %xmm4
    addsd %xmm4, %xmm3
    movsd const_2(%rip), %xmm0
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm3
    
    # Sum deltas
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # Multiply by 0.125 and add B[i,j,k]
    movsd const_0125(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm7, %xmm0
    addsd %xmm1, %xmm0
    
    # Store A[i,j,k]
    movsd %xmm0, (%rdx, %r14, 8)
    
    inc %r12
    jmp .Lk_loop_2
.Lk_loop_2_end:
    inc %r10
    jmp .Lj_loop_2
.Lj_loop_2_end:
    inc %r8
    jmp .Li_loop_2
.Li_loop_2_end:
    
    dec %rdi
    jnz .Ltime_loop
    
.Ldone:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
