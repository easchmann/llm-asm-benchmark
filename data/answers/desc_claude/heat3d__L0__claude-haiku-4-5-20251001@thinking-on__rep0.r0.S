.global heat3d

heat3d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    movq %rsi, %r8          # r8 = n
    leaq -1(%rsi), %r11     # r11 = n-1
    
    # Calculate n*n*8 (stride for i direction)
    movq %rsi, %r12
    imulq %rsi, %r12        # r12 = n*n
    shlq $3, %r12           # r12 = n*n*8
    
    # Calculate n*8 (stride for j direction)
    movq %rsi, %r13
    shlq $3, %r13           # r13 = n*8
    
    xorq %r14, %r14         # r14 = timestep counter
    
.Ltimestep_loop:
    cmpq %rdi, %r14
    jge .Ldone
    
    # Phase 1: compute B from A
    movq $1, %r9            # r9 = i
    
.Li1_loop:
    cmpq %r11, %r9
    jge .Li1_loop_end
    
    movq $1, %r10           # r10 = j
    
.Lj1_loop:
    cmpq %r11, %r10
    jge .Lj1_loop_end
    
    movq $1, %rbx           # rbx = k
    
.Lk1_loop:
    cmpq %r11, %rbx
    jge .Lk1_loop_end
    
    # Calculate offset = ((i*n + j)*n + k)*8
    movq %r9, %rax
    imulq %r8, %rax         # rax = i*n
    addq %r10, %rax         # rax = i*n + j
    imulq %r8, %rax         # rax = (i*n+j)*n
    addq %rbx, %rax         # rax = (i*n+j)*n+k
    shlq $3, %rax           # rax = offset in bytes
    
    # Load center value
    movsd (%rdx, %rax), %xmm0          # A[i,j,k]
    
    # Load A[i+1,j,k]
    movq %rax, %r15
    addq %r12, %r15
    movsd (%rdx, %r15), %xmm1
    
    # Load A[i-1,j,k]
    movq %rax, %r15
    subq %r12, %r15
    movsd (%rdx, %r15), %xmm2
    
    # Load A[i,j+1,k]
    movq %rax, %r15
    addq %r13, %r15
    movsd (%rdx, %r15), %xmm3
    
    # Load A[i,j-1,k]
    movq %rax, %r15
    subq %r13, %r15
    movsd (%rdx, %r15), %xmm4
    
    # Load A[i,j,k+1]
    movsd 8(%rdx, %rax), %xmm5
    
    # Load A[i,j,k-1]
    movsd -8(%rdx, %rax), %xmm6
    
    # Sum neighbors
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    # Multiply by 0.125
    movsd c0125(%rip), %xmm7
    mulsd %xmm7, %xmm1
    
    # Add 0.25 * A[i,j,k]
    movsd c025(%rip), %xmm7
    movsd %xmm0, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    
    # Store in B
    movsd %xmm1, (%rcx, %rax)
    
    incq %rbx
    jmp .Lk1_loop
    
.Lk1_loop_end:
    incq %r10
    jmp .Lj1_loop
    
.Lj1_loop_end:
    incq %r9
    jmp .Li1_loop
    
.Li1_loop_end:
    # Phase 2: compute A from B
    movq $1, %r9            # r9 = i
    
.Li2_loop:
    cmpq %r11, %r9
    jge .Li2_loop_end
    
    movq $1, %r10           # r10 = j
    
.Lj2_loop:
    cmpq %r11, %r10
    jge .Lj2_loop_end
    
    movq $1, %rbx           # rbx = k
    
.Lk2_loop:
    cmpq %r11, %rbx
    jge .Lk2_loop_end
    
    # Calculate offset = ((i*n + j)*n + k)*8
    movq %r9, %rax
    imulq %r8, %rax
    addq %r10, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    shlq $3, %rax
    
    # Load center value
    movsd (%rcx, %rax), %xmm0          # B[i,j,k]
    
    # Load B[i+1,j,k]
    movq %rax, %r15
    addq %r12, %r15
    movsd (%rcx, %r15), %xmm1
    
    # Load B[i-1,j,k]
    movq %rax, %r15
    subq %r12, %r15
    movsd (%rcx, %r15), %xmm2
    
    # Load B[i,j+1,k]
    movq %rax, %r15
    addq %r13, %r15
    movsd (%rcx, %r15), %xmm3
    
    # Load B[i,j-1,k]
    movq %rax, %r15
    subq %r13, %r15
    movsd (%rcx, %r15), %xmm4
    
    # Load B[i,j,k+1]
    movsd 8(%rcx, %rax), %xmm5
    
    # Load B[i,j,k-1]
    movsd -8(%rcx, %rax), %xmm6
    
    # Sum neighbors
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    # Multiply by 0.125
    movsd c0125(%rip), %xmm7
    mulsd %xmm7, %xmm1
    
    # Add 0.25 * B[i,j,k]
    movsd c025(%rip), %xmm7
    movsd %xmm0, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    
    # Store in A
    movsd %xmm1, (%rdx, %rax)
    
    incq %rbx
    jmp .Lk2_loop
    
.Lk2_loop_end:
    incq %r10
    jmp .Lj2_loop
    
.Lj2_loop_end:
    incq %r9
    jmp .Li2_loop
    
.Li2_loop_end:
    incq %r14
    jmp .Ltimestep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
c0125: .double 0.125
c025:  .double 0.25
