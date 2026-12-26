.section .text
.globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

mvt:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Check if n < 1
    cmp $1, %rdi
    jl .done
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = x1
    mov %rdx, %r14      # r14 = x2
    mov %rcx, %r15      # r15 = y_1
    mov %r8, %rbx       # rbx = y_2
    # r9 already contains A
    
    # First part: x1[i] += sum_j A[i][j] * y_1[j]
    xor %r10, %r10      # r10 = i = 0
    
.loop_i_x1:
    cmp %r12, %r10
    jge .start_x2_loop
    
    # Initialize sum to 0 for row i
    xorpd %xmm0, %xmm0  # xmm0 = 0.0 (will hold sum)
    
    xor %r11, %r11      # r11 = j = 0
    
.loop_j_x1:
    cmp %r12, %r11
    jge .accumulate_x1
    
    # Load A[i*n + j]
    mov %r10, %rax
    imul %r12, %rax     # rax = i*n
    add %r11, %rax      # rax = i*n + j
    movsd (%r9,%rax,8), %xmm1
    
    # Load y_1[j]
    movsd (%r15,%r11,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop_j_x1
    
.accumulate_x1:
    # Add sum to x1[i]
    movsd (%r13,%r10,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%r10,8)
    
    inc %r10
    jmp .loop_i_x1
    
.start_x2_loop:
    # Second part: x2[i] += sum_j A[j][i] * y_2[j]
    xor %r10, %r10      # r10 = i = 0
    
.loop_i_x2:
    cmp %r12, %r10
    jge .done
    
    # Initialize sum to 0 for column i
    xorpd %xmm0, %xmm0  # xmm0 = 0.0 (will hold sum)
    
    xor %r11, %r11      # r11 = j = 0
    
.loop_j_x2:
    cmp %r12, %r11
    jge .accumulate_x2
    
    # Load A[j*n + i]
    mov %r11, %rax
    imul %r12, %rax     # rax = j*n
    add %r10, %rax      # rax = j*n + i
    movsd (%r9,%rax,8), %xmm1
    
    # Load y_2[j]
    movsd (%rbx,%r11,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop_j_x2
    
.accumulate_x2:
    # Add sum to x2[i]
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%r10,8)
    
    inc %r10
    jmp .loop_i_x2
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
