.text
.globl heat3d
heat3d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    cmp $0, %rdi
    jle .Ldone
    cmp $3, %rsi
    jl .Ldone
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = tsteps
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B
    
    # Precompute n^2 and n-1
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, %rbx          # rbx = n^2
    
    mov %r13, %r11
    sub $1, %r11            # r11 = n-1 (loop limit)
    
.Ltstep:
    # First phase: update B from A
    mov $1, %r8             # i = 1
.Li1:
    cmp %r11, %r8
    jge .Li1_end
    
    mov $1, %r9             # j = 1
.Lj1:
    cmp %r11, %r9
    jge .Lj1_end
    
    # Compute base = (i*n + j)*n
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    imul %r13, %r10
    
    mov $1, %rcx            # k = 1
.Lk1:
    cmp %r11, %rcx
    jge .Lk1_end
    
    # idx = base + k
    mov %r10, %rdx
    add %rcx, %rdx
    
    # Load center
    movsd (%r14, %rdx, 8), %xmm0
    
    # i-direction: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov %rdx, %rsi
    add %rbx, %rsi
    movsd (%r14, %rsi, 8), %xmm1
    mov %rdx, %rsi
    sub %rbx, %rsi
    movsd (%r14, %rsi, 8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # j-direction: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov %rdx, %rsi
    add %r13, %rsi
    movsd (%r14, %rsi, 8), %xmm2
    mov %rdx, %rsi
    sub %r13, %rsi
    movsd (%r14, %rsi, 8), %xmm3
    addsd %xmm3, %xmm2
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    
    # k-direction: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov %rdx, %rsi
    add $1, %rsi
    movsd (%r14, %rsi, 8), %xmm3
    mov %rdx, %rsi
    sub $1, %rsi
    movsd (%r14, %rsi, 8), %xmm4
    addsd %xmm4, %xmm3
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    
    # Sum Laplacians
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # Multiply by 0.125 and add center
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in B
    movsd %xmm1, (%r15, %rdx, 8)
    
    inc %rcx
    jmp .Lk1
.Lk1_end:
    inc %r9
    jmp .Lj1
.Lj1_end:
    inc %r8
    jmp .Li1
.Li1_end:
    
    # Second phase: update A from B
    mov $1, %r8
.Li2:
    cmp %r11, %r8
    jge .Li2_end
    
    mov $1, %r9
.Lj2:
    cmp %r11, %r9
    jge .Lj2_end
    
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    imul %r13, %r10
    
    mov $1, %rcx
.Lk2:
    cmp %r11, %rcx
    jge .Lk2_end
    
    mov %r10, %rdx
    add %rcx, %rdx
    
    movsd (%r15, %rdx, 8), %xmm0
    
    # i-direction from B
    mov %rdx, %rsi
    add %rbx, %rsi
    movsd (%r15, %rsi, 8), %xmm1
    mov %rdx, %rsi
    sub %rbx, %rsi
    movsd (%r15, %rsi, 8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # j-direction from B
    mov %rdx, %rsi
    add %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm2
    mov %rdx, %rsi
    sub %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm3
    addsd %xmm3, %xmm2
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    
    # k-direction from B
    mov %rdx, %rsi
    add $1, %rsi
    movsd (%r15, %rsi, 8), %xmm3
    mov %rdx, %rsi
    sub $1, %rsi
    movsd (%r15, %rsi, 8), %xmm4
    addsd %xmm4, %xmm3
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    
    # Sum Laplacians
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # Multiply by 0.125 and add center
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in A
    movsd %xmm1, (%r14, %rdx, 8)
    
    inc %rcx
    jmp .Lk2
.Lk2_end:
    inc %r9
    jmp .Lj2
.Lj2_end:
    inc %r8
    jmp .Li2
.Li2_end:
    
    # Next timestep
    dec %r12
    jnz .Ltstep
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 0.125
