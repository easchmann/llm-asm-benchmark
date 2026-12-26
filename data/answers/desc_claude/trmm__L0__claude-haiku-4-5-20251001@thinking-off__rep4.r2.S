.section .text
.globl trmm

trmm:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    movsd %xmm0, -8(%rsp)   # Save alpha on stack
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B
    
    # Check if m < 1 or n < 1
    cmpq $1, %r12
    jl .Ldone
    cmpq $1, %r13
    jl .Ldone
    
    # Outer loop: for i = 0 to m-1
    xorq %r8, %r8           # r8 = i
    
.Li_loop:
    cmpq %r12, %r8
    jge .Ldone
    
    # Middle loop: for j = 0 to n-1
    xorq %r9, %r9           # r9 = j
    
.Lj_loop:
    cmpq %r13, %r9
    jge .Li_next
    
    # Load B[i*n + j] into xmm1
    mov %r8, %rax
    imulq %r13, %rax        # rax = i * n
    add %r9, %rax           # rax = i*n + j
    movsd (%r15,%rax,8), %xmm1  # xmm1 = B[i*n + j]
    
    # Inner loop: for k = i+1 to m-1
    mov %r8, %r10
    addq $1, %r10           # r10 = i + 1
    
.Lk_loop:
    cmpq %r12, %r10
    jge .Lk_done
    
    # Load A[k*m + i]
    mov %r10, %rax
    imulq %r12, %rax        # rax = k * m
    add %r8, %rax           # rax = k*m + i
    movsd (%r14,%rax,8), %xmm2  # xmm2 = A[k*m + i]
    
    # Load B[k*n + j]
    mov %r10, %rax
    imulq %r13, %rax        # rax = k * n
    add %r9, %rax           # rax = k*n + j
    movsd (%r15,%rax,8), %xmm3  # xmm3 = B[k*n + j]
    
    # B[i*n + j] += A[k*m + i] * B[k*n + j]
    mulsd %xmm3, %xmm2      # xmm2 = A[k*m + i] * B[k*n + j]
    addsd %xmm2, %xmm1      # xmm1 += xmm2
    
    addq $1, %r10
    jmp .Lk_loop
    
.Lk_done:
    # B[i*n + j] *= alpha
    movsd -8(%rsp), %xmm0   # Load alpha
    mulsd %xmm0, %xmm1      # xmm1 *= alpha
    
    # Store result back to B[i*n + j]
    mov %r8, %rax
    imulq %r13, %rax        # rax = i * n
    add %r9, %rax           # rax = i*n + j
    movsd %xmm1, (%r15,%rax,8)  # B[i*n + j] = xmm1
    
    addq $1, %r9
    jmp .Lj_loop
    
.Li_next:
    addq $1, %r8
    jmp .Li_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
