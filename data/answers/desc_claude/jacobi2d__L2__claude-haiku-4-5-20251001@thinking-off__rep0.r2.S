.globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

jacobi2d:
    cmp $0, %rdi        # if tsteps <= 0, return
    jle .Lend
    cmp $3, %rsi        # if n < 3, return (no interior points)
    jl .Lend
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    xor %r8, %r8        # r8 = current timestep (0)
    
.Ltimestep_loop:
    cmp %r12, %r8
    jge .Ldone_all
    
    # Phase 1: Compute B from A
    mov $1, %r9         # r9 = i (row)
    
.Lrow_loop_b:
    lea -2(%r13), %rax  # rax = n - 2
    cmp %rax, %r9
    jg .Lphase2
    
    mov $1, %r10        # r10 = j (column)
    
.Lcol_loop_b:
    cmp %rax, %r10
    jg .Lnext_row_b
    
    # Calculate base index: i*n + j
    mov %r9, %rbx
    imul %r13, %rbx     # rbx = i*n
    add %r10, %rbx      # rbx = i*n + j
    
    # Load A[i,j]
    movsd (%r14,%rbx,8), %xmm0
    
    # Load A[i,j-1] (index: i*n + j - 1)
    movsd -8(%r14,%rbx,8), %xmm1
    
    # Load A[i,j+1] (index: i*n + j + 1)
    movsd 8(%r14,%rbx,8), %xmm2
    
    # Load A[i-1,j] (index: (i-1)*n + j = i*n + j - n)
    mov %r13, %rax
    imul $8, %rax       # rax = n * 8
    movsd -(%r14,%rbx,8), %xmm3
    movsd (%r14,%rbx,8), %xmm3
    sub %rax, %rbx      # temporarily subtract for addressing
    movsd (%r14,%rbx,8), %xmm3
    add %rax, %rbx      # restore rbx
    
    # Load A[i+1,j] (index: (i+1)*n + j = i*n + j + n)
    add %rax, %rbx      # temporarily add for addressing
    movsd (%r14,%rbx,8), %xmm4
    sub %rax, %rbx      # restore rbx
    
    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd .L0p2(%rip), %xmm0
    
    # Store in B[i,j]
    movsd %xmm0, (%r15,%rbx,8)
    
    inc %r10
    jmp .Lcol_loop_b
    
.Lnext_row_b:
    inc %r9
    jmp .Lrow_loop_b
    
.Lphase2:
    # Phase 2: Compute A from B
    mov $1, %r9         # r9 = i (row)
    
.Lrow_loop_a:
    lea -2(%r13), %rax  # rax = n - 2
    cmp %rax, %r9
    jg .Lnext_timestep
    
    mov $1, %r10        # r10 = j (column)
    
.Lcol_loop_a:
    cmp %rax, %r10
    jg .Lnext_row_a
    
    # Calculate base index: i*n + j
    mov %r9, %rbx
    imul %r13, %rbx     # rbx = i*n
    add %r10, %rbx      # rbx = i*n + j
    
    # Load B[i,j]
    movsd (%r15,%rbx,8), %xmm0
    
    # Load B[i,j-1]
    movsd -8(%r15,%rbx,8), %xmm1
    
    # Load B[i,j+1]
    movsd 8(%r15,%rbx,8), %xmm2
    
    # Load B[i-1,j]
    mov %r13, %rax
    imul $8, %rax       # rax = n * 8
    sub %rax, %rbx
    movsd (%r15,%rbx,8), %xmm3
    add %rax, %rbx
    
    # Load B[i+1,j]
    add %rax, %rbx
    movsd (%r15,%rbx,8), %xmm4
    sub %rax, %rbx
    
    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd .L0p2(%rip), %xmm0
    
    # Store in A[i,j]
    movsd %xmm0, (%r14,%rbx,8)
    
    inc %r10
    jmp .Lcol_loop_a
    
.Lnext_row_a:
    inc %r9
    jmp .Lrow_loop_a
    
.Lnext_timestep:
    inc %r8
    jmp .Ltimestep_loop
    
.Ldone_all:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lend:
    ret

.section .rodata
.align 8
.L0p2:
    .double 0.2
