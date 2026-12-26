.text
.globl jacobi1d

jacobi1d:
    # Arguments (System V x86-64):
    # rdi = tsteps (number of timesteps)
    # rsi = n (array size)
    # rdx = A (pointer to first array)
    # rcx = B (pointer to second array)
    
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    
    xor %r14, %r14  # r14 = timestep counter
    
.tsteps_loop:
    cmp %r12, %r14
    jge .done
    
    mov $1, %r8     # r8 = i = 1
    mov %r13, %r9
    dec %r9         # r9 = n - 1
    
.b_loop:
    cmp %r9, %r8    # if i >= n-1, exit
    jge .a_loop_start
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    lea (%rdx, %r8, 8), %rax    # rax = &A[i]
    movsd -8(%rax), %xmm0       # xmm0 = A[i-1]
    addsd (%rax), %xmm0         # xmm0 += A[i]
    addsd 8(%rax), %xmm0        # xmm0 += A[i+1]
    
    divsd .div3(%rip), %xmm0    # xmm0 /= 3
    
    lea (%rcx, %r8, 8), %rax    # rax = &B[i]
    movsd %xmm0, (%rax)         # B[i] = xmm0
    
    inc %r8
    jmp .b_loop
    
.a_loop_start:
    mov $1, %r8     # r8 = i = 1
    
.a_loop:
    cmp %r9, %r8    # if i >= n-1, exit
    jge .next_timestep
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    lea (%rcx, %r8, 8), %rax    # rax = &B[i]
    movsd -8(%rax), %xmm0       # xmm0 = B[i-1]
    addsd (%rax), %xmm0         # xmm0 += B[i]
    addsd 8(%rax), %xmm0        # xmm0 += B[i+1]
    
    divsd .div3(%rip), %xmm0    # xmm0 /= 3
    
    lea (%rdx, %r8, 8), %rax    # rax = &A[i]
    movsd %xmm0, (%rax)         # A[i] = xmm0
    
    inc %r8
    jmp .a_loop
    
.next_timestep:
    inc %r14
    jmp .tsteps_loop
    
.done:
    pop %r14
    pop %r13
    pop %r12
    ret

.data
.align 8
.div3:
    .double 3.0
