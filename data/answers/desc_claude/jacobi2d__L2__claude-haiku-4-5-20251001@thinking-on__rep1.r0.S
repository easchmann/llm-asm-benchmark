.globl jacobi2d
.text

jacobi2d:
    # Parameters (System V AMD64 ABI):
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n (will become n-2)
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    sub $2, %r13        # r13 = n - 2 (loop bound)
    movsd .LC0(%rip), %xmm6  # xmm6 = 0.2
    mov %rsi, %r11      # r11 = n (for indices)
    
    xor %rbx, %rbx      # rbx = tstep counter
    
.Ltstep_loop:
    cmp %r12, %rbx
    jge .Ldone
    
    # ===== Compute B from A =====
    mov $1, %r8         # r8 = i
.Lb_loop_i:
    cmp %r13, %r8
    jg .Lb_loop_i_done
    
    mov $1, %r9         # r9 = j
.Lb_loop_j:
    cmp %r13, %r9
    jg .Lb_loop_j_done
    
    # Index: i*n + j
    mov %r8, %rax
    imul %r11, %rax
    add %r9, %rax
    
    # Load A[i,j]
    movsd (%r14,%rax,8), %xmm0
    
    # Add A[i,j-1]
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r14,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i,j+1]
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r14,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i+1,j]
    mov %r8, %rcx
    add $1, %rcx
    imul %r11, %rcx
    add %r9, %rcx
    movsd (%r14,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i-1,j]
    mov %r8, %rcx
    sub $1, %rcx
    imul %r11, %rcx
    add %r9, %rcx
    movsd (%r14,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm6, %xmm0
    
    # Store to B[i,j]
    mov %r8, %rcx
    imul %r11, %rcx
    add %r9, %rcx
    movsd %xmm0, (%r15,%rcx,8)
    
    inc %r9
    jmp .Lb_loop_j
    
.Lb_loop_j_done:
    inc %r8
    jmp .Lb_loop_i
    
.Lb_loop_i_done:
    
    # ===== Compute A from B =====
    mov $1, %r8         # r8 = i
.La_loop_i:
    cmp %r13, %r8
    jg .La_loop_i_done
    
    mov $1, %r9         # r9 = j
.La_loop_j:
    cmp %r13, %r9
    jg .La_loop_j_done
    
    # Index: i*n + j
    mov %r8, %rax
    imul %r11, %rax
    add %r9, %rax
    
    # Load B[i,j]
    movsd (%r15,%rax,8), %xmm0
    
    # Add B[i,j-1]
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r15,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i,j+1]
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r15,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i+1,j]
    mov %r8, %rcx
    add $1, %rcx
    imul %r11, %rcx
    add %r9, %rcx
    movsd (%r15,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i-1,j]
    mov %r8, %rcx
    sub $1, %rcx
    imul %r11, %rcx
    add %r9, %rcx
    movsd (%r15,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm6, %xmm0
    
    # Store to A[i,j]
    mov %r8, %rcx
    imul %r11, %rcx
    add %r9, %rcx
    movsd %xmm0, (%r14,%rcx,8)
    
    inc %r9
    jmp .La_loop_j
    
.La_loop_j_done:
    inc %r8
    jmp .La_loop_i
    
.La_loop_i_done:
    
    inc %rbx
    jmp .Ltstep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.LC0:
    .double 0.2
