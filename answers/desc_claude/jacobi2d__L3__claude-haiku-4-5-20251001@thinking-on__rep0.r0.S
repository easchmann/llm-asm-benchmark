.globl jacobi2d
jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    cmp $1, %rdi
    jl .exit
    cmp $3, %rsi
    jl .exit
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # tsteps
    mov %rsi, %r13      # n
    mov %rdx, %r14      # A
    mov %rcx, %r15      # B
    
    movsd .coeff(%rip), %xmm7   # 0.2
    
    mov %r13, %r11
    dec %r11            # n - 1 (loop limit)
    
    xor %r8, %r8        # t = 0
    
.t_loop:
    cmp %r12, %r8
    jge .t_done
    
    # === Update B from A ===
    mov $1, %r9         # i = 1
.b_i_loop:
    cmp %r11, %r9
    jge .b_done
    
    mov $1, %r10        # j = 1
.b_j_loop:
    cmp %r11, %r10
    jge .b_i_next
    
    # Compute index for (i, j): idx = i*n + j
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load A[i,j] + neighbors
    movsd (%r14,%rax,8), %xmm0
    
    # A[i-1,j]
    mov %rax, %rbx
    sub %r13, %rbx
    movsd (%r14,%rbx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i+1,j]
    mov %rax, %rbx
    add %r13, %rbx
    movsd (%r14,%rbx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i,j-1]
    movsd -8(%r14,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i,j+1]
    movsd 8(%r14,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2 and store in B[i,j]
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r10
    jmp .b_j_loop
    
.b_i_next:
    inc %r9
    jmp .b_i_loop
    
.b_done:
    # === Update A from B ===
    mov $1, %r9         # i = 1
.a_i_loop:
    cmp %r11, %r9
    jge .a_done
    
    mov $1, %r10        # j = 1
.a_j_loop:
    cmp %r11, %r10
    jge .a_i_next
    
    # Compute index for (i, j): idx = i*n + j
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load B[i,j] + neighbors
    movsd (%r15,%rax,8), %xmm0
    
    # B[i-1,j]
    mov %rax, %rbx
    sub %r13, %rbx
    movsd (%r15,%rbx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i+1,j]
    mov %rax, %rbx
    add %r13, %rbx
    movsd (%r15,%rbx,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i,j-1]
    movsd -8(%r15,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i,j+1]
    movsd 8(%r15,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2 and store in A[i,j]
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r14,%rax,8)
    
    inc %r10
    jmp .a_j_loop
    
.a_i_next:
    inc %r9
    jmp .a_i_loop
    
.a_done:
    inc %r8
    jmp .t_loop
    
.t_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.exit:
    ret

.section .rodata
.align 8
.coeff:
    .double 0.2
