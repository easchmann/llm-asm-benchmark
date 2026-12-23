.global jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

jacobi2d:
    # Handle edge cases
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
    
    # Save arguments
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # Pre-calculate n as double for offset calculations
    mov $0, %r8         # r8 will track current timestep
    
.Ltimestep_loop:
    cmp %r12, %r8
    jge .Ldone_all
    
    # Compute B from A
    mov $1, %r9         # r9 = i (row)
    
.Lrow_loop_b:
    mov %r13, %rax
    sub $2, %rax        # n-2
    cmp %rax, %r9
    jg .Lswap_arrays
    
    mov $1, %r10        # r10 = j (column)
    
.Lcol_loop_b:
    cmp %rax, %r10
    jg .Lnext_row_b
    
    # Calculate index: i*n + j
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    
    # Load A[i,j], A[i,j-1], A[i,j+1], A[i-1,j], A[i+1,j]
    movsd (%r14,%rbx,8), %xmm0     # A[i,j]
    
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    sub $1, %rax
    movsd (%r14,%rax,8), %xmm1     # A[i,j-1]
    
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    add $1, %rax
    movsd (%r14,%rax,8), %xmm2     # A[i,j+1]
    
    mov %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm3     # A[i-1,j]
    
    mov %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm4     # A[i+1,j]
    
    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    movsd .L0p2(%rip), %xmm5
    mulsd %xmm5, %xmm0
    
    # Store in B[i,j]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r10
    jmp .Lcol_loop_b
    
.Lnext_row_b:
    inc %r9
    jmp .Lrow_loop_b
    
.Lswap_arrays:
    # Compute A from B
    mov $1, %r9         # r9 = i (row)
    
.Lrow_loop_a:
    mov %r13, %rax
    sub $2, %rax        # n-2
    cmp %rax, %r9
    jg .Lnext_timestep
    
    mov $1, %r10        # r10 = j (column)
    
.Lcol_loop_a:
    cmp %rax, %r10
    jg .Lnext_row_a
    
    # Calculate index: i*n + j
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    
    # Load B[i,j], B[i,j-1], B[i,j+1], B[i-1,j], B[i+1,j]
    movsd (%r15,%rbx,8), %xmm0     # B[i,j]
    
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    sub $1, %rax
    movsd (%r15,%rax,8), %xmm1     # B[i,j-1]
    
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    add $1, %rax
    movsd (%r15,%rax,8), %xmm2     # B[i,j+1]
    
    mov %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm3     # B[i-1,j]
    
    mov %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm4     # B[i+1,j]
    
    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    movsd .L0p2(%rip), %xmm5
    mulsd %xmm5, %xmm0
    
    # Store in A[i,j]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm0, (%r14,%rax,8)
    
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
.L0p2:
    .double 0.2
