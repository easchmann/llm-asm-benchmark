.globl heat3d

heat3d:
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save input parameters
    mov %rdi, -8(%rbp)          # tsteps on stack
    mov %rsi, %r9               # n
    mov %rdx, %r10              # A
    mov %rcx, %r11              # B
    
    # Check n >= 3
    cmp $3, %r9
    jl .Ldone
    
    # Check tsteps >= 1
    mov -8(%rbp), %rax
    cmp $1, %rax
    jl .Ldone
    
    # Precompute scaled offsets
    mov %r9, %r12
    shl $3, %r12                # r12 = n * 8 (for j dimension offset in bytes)
    
    mov %r9, %r13
    imul %r9, %r13
    shl $3, %r13                # r13 = n*n * 8 (for i dimension offset in bytes)
    
    # Load constants
    movsd .L0125(%rip), %xmm14  # 0.125
    movsd .L2(%rip), %xmm15     # 2.0
    
    xor %rax, %rax              # t = 0
    mov -8(%rbp), %rcx          # timestep limit
    
.Lt:
    cmp %rcx, %rax
    jge .Ldone
    
    # First phase: compute B from A
    mov $1, %r14                # i = 1
.Li1:
    cmp %r9, %r14
    jge .Li1_end
    
    mov $1, %r15                # j = 1
.Lj1:
    cmp %r9, %r15
    jge .Lj1_end
    
    mov $1, %rbx                # k = 1
.Lk1:
    cmp %r9, %rbx
    jge .Lk1_end
    
    # Compute index = (i*n + j)*n + k, then multiply by 8 for byte offset
    mov %r14, %r8
    imul %r9, %r8
    add %r15, %r8
    imul %r9, %r8
    add %rbx, %r8
    shl $3, %r8                 # r8 = byte offset
    
    # Load center and 6 neighbors from A
    movsd (%r10, %r8), %xmm0    # center
    
    movsd -8(%r10, %r8), %xmm1  # k-1
    movsd 8(%r10, %r8), %xmm2   # k+1
    
    mov %r8, %rsi
    sub %r12, %rsi              # offset for j-1
    movsd (%r10, %rsi), %xmm3
    
    mov %r8, %rsi
    add %r12, %rsi              # offset for j+1
    movsd (%r10, %rsi), %xmm4
    
    mov %r8, %rsi
    sub %r13, %rsi              # offset for i-1
    movsd (%r10, %rsi), %xmm5
    
    mov %r8, %rsi
    add %r13, %rsi              # offset for i+1
    movsd (%r10, %rsi), %xmm6
    
    # Compute Laplacian: sum of (neighbor_pair - 2*center) * 0.125 for each dimension
    pxor %xmm7, %xmm7           # accumulator
    
    # i dimension: (A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k]) * 0.125
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm8
    mulsd %xmm15, %xmm8         # 2*center
    subsd %xmm8, %xmm5
    mulsd %xmm14, %xmm5         # *= 0.125
    addsd %xmm5, %xmm7
    
    # j dimension
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm8
    mulsd %xmm15, %xmm8
    subsd %xmm8, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm7
    
    # k dimension
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm8
    mulsd %xmm15, %xmm8
    subsd %xmm8, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm7
    
    # Add original center value
    addsd %xmm0, %xmm7
    
    # Store result to B
    movsd %xmm7, (%r11, %r8)
    
    inc %rbx
    jmp .Lk1
    
.Lk1_end:
    inc %r15
    jmp .Lj1
    
.Lj1_end:
    inc %r14
    jmp .Li1
    
.Li1_end:
    
    # Second phase: compute A from B
    mov $1, %r14                # i = 1
.Li2:
    cmp %r9, %r14
    jge .Li2_end
    
    mov $1, %r15                # j = 1
.Lj2:
    cmp %r9, %r15
    jge .Lj2_end
    
    mov $1, %rbx                # k = 1
.Lk2:
    cmp %r9, %rbx
    jge .Lk2_end
    
    # Compute byte offset
    mov %r14, %r8
    imul %r9, %r8
    add %r15, %r8
    imul %r9, %r8
    add %rbx, %r8
    shl $3, %r8
    
    # Load from B
    movsd (%r11, %r8), %xmm0
    
    movsd -8(%r11, %r8), %xmm1
    movsd 8(%r11, %r8), %xmm2
    
    mov %r8, %rsi
    sub %r12, %rsi
    movsd (%r11, %rsi), %xmm3
    
    mov %r8, %rsi
    add %r12, %rsi
    movsd (%r11, %rsi), %xmm4
    
    mov %r8, %rsi
    sub %r13, %rsi
    movsd (%r11, %rsi), %xmm5
    
    mov %r8, %rsi
    add %r13, %rsi
    movsd (%r11, %rsi), %xmm6
    
    # Compute Laplacian
    pxor %xmm7, %xmm7
    
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm8
    mulsd %xmm15, %xmm8
    subsd %xmm8, %xmm5
    mulsd %xmm14, %xmm5
    addsd %xmm5, %xmm7
    
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm8
    mulsd %xmm15, %xmm8
    subsd %xmm8, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm7
    
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm8
    mulsd %xmm15, %xmm8
    subsd %xmm8, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm7
    
    addsd %xmm0, %xmm7
    
    # Store result to A
    movsd %xmm7, (%r10, %r8)
    
    inc %rbx
    jmp .Lk2
    
.Lk2_end:
    inc %r15
    jmp .Lj2
    
.Lj2_end:
    inc %r14
    jmp .Li2
    
.Li2_end:
    
    inc %rax
    jmp .Lt
    
.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.L2:
    .double 2.0
.align 8
.L0125:
    .double 0.125
