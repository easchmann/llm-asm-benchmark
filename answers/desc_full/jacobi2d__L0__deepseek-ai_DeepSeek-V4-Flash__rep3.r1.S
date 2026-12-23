# jacobi2d.S
# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

    .text
    .globl jacobi2d

jacobi2d:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    # Save original arguments
    mov    %rdi, %r14        # r14 = tsteps
    mov    %rsi, %r15        # r15 = n
    mov    %rdx, %r12        # r12 = A
    mov    %rcx, %r13        # r13 = B
    
    # Compute interior bounds
    lea    -1(%r15), %r8     # r8 = n-1 (exclusive upper bound for j)
    lea    -2(%r15), %r9     # r9 = n-2 (exclusive upper bound for i interior count)
    
    # Load 0.2 constant
    movsd  .Lscale(%rip), %xmm6
    
    # Outer time loop
.Ltloop:
    test   %r14, %r14
    jz     .Ldone
    dec    %r14              # tsteps--
    
    # ============================================================
    # Phase 1: Compute B from A
    # B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # ============================================================
    
    # Initialize row pointers
    # A_row = A + n (start at i=1)
    # B_row = B + n (start at i=1)
    mov    %r12, %rax        # rax = A base
    mov    %r13, %rbx        # rbx = B base
    lea    (%rax,%r15,8), %rax   # rax = A + n*8 (points to A[1][0])
    lea    (%rbx,%r15,8), %rbx   # rbx = B + n*8 (points to B[1][0])
    
    xor    %r10, %r10        # i = 0 (relative index for interior rows)
    
.LrowB:
    cmp    %r9, %r10
    jge    .LdoneB
    
    # Current row: A[i+1], next row: A[i+2], previous row: A[i]
    # For interior i (1..n-2), we have:
    #   A_i   = A + (i)*n
    #   A_i1  = A + (i+1)*n
    #   A_i2  = A + (i+2)*n
    mov    %rax, %rcx        # rcx = A[i] (previous row pointer)
    add    %r15, %rdx        # rdx = A[i+1] (current row)
    # Actually let's compute more carefully:
    lea    (%r12,%r10,8), %r11    # r11 = A + i*n (but i starts at 0 here, need i+1)
    # Better: 
    # r11 = A + (i+1)*n = A + i*n + n
    # We'll use: A_prev = A + i*n, A_cur = A + (i+1)*n, A_next = A + (i+2)*n
    mov    %r12, %rsi        # rsi = A base
    add    %r10, %r10        # double i for multiplication? No, let me just multiply
    mov    %r10, %r11
    imul   %r15, %r11        # r11 = i*n
    add    %r12, %r11        # r11 = A + i*n (previous row)
    lea    (%r11,%r15,8), %rdi    # rdi = A + (i+1)*n (current row)
    lea    (%rdi,%r15,8), %rdx    # rdx = A + (i+2)*n (next row)
    
    # B_row = B + (i+1)*n
    mov    %r13, %rsi
    mov    %r10, %rbp
    imul   %r15, %rbp        # rbp = i*n
    add    %r13, %rbp        # rbp = B + i*n
    lea    (%rbp,%r15,8), %rax    # rax = B + (i+1)*n (current row for B)
    
    xor    %rcx, %rcx        # j = 0
    
.LcolB:
    cmp    %r8, %rcx
    jge    .LnextBrow
    
    # Load A values
    movsd  (%rdi,%rcx,8), %xmm0   # A[i+1][j]
    movsd  -8(%rdi,%rcx,8), %xmm1 # A[i+1][j-1]
    movsd  8(%rdi,%rcx,8), %xmm2  # A[i+1][j+1]
    movsd  (%rdx,%rcx,8), %xmm3   # A[i+2][j]
    movsd  (%r11,%rcx,8), %xmm4   # A[i][j]
    
    # Add all 5 values
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd  %xmm6, %xmm0
    
    # Store to B
    movsd  %xmm0, (%rax,%rcx,8)
    
    inc    %rcx
    jmp    .LcolB
    
.LnextBrow:
    inc    %r10                # i++
    jmp    .LrowB
    
.LdoneB:
    
    # ============================================================
    # Phase 2: Compute A from B
    # A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # ============================================================
    
    # Reset i counter
    xor    %r10, %r10
    
.LrowA:
    cmp    %r9, %r10
    jge    .LdoneA
    
    # Compute row pointers for B
    mov    %r13, %r11        # r11 = B + i*n (previous row)
    mov    %r10, %rdi
    imul   %r15, %rdi        # rdi = i*n
    add    %r13, %rdi        # rdi = B + i*n (previous row)
    lea    (%rdi,%r15,8), %rsi    # rsi = B + (i+1)*n (current row)
    lea    (%rsi,%r15,8), %rdx    # rdx = B + (i+2)*n (next row)
    
    # A_row = A + (i+1)*n
    mov    %r12, %rax
    mov    %r10, %rbp
    imul   %r15, %rbp        # rbp = i*n
    add    %r12, %rbp        # rbp = A + i*n
    lea    (%rbp,%r15,8), %rax    # rax = A + (i+1)*n
    
    xor    %rcx, %rcx        # j = 0
    
.LcolA:
    cmp    %r8, %rcx
    jge    .LnextArow
    
    # Load B values
    movsd  (%rsi,%rcx,8), %xmm0   # B[i+1][j]
    movsd  -8(%rsi,%rcx,8), %xmm1 # B[i+1][j-1]
    movsd  8(%rsi,%rcx,8), %xmm2  # B[i+1][j+1]
    movsd  (%rdx,%rcx,8), %xmm3   # B[i+2][j]
    movsd  (%rdi,%rcx,8), %xmm4   # B[i][j]
    
    # Add all 5 values
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd  %xmm6, %xmm0
    
    # Store to A
    movsd  %xmm0, (%rax,%rcx,8)
    
    inc    %rcx
    jmp    .LcolA
    
.LnextArow:
    inc    %r10                # i++
    jmp    .LrowA
    
.LdoneA:
    
    jmp    .Ltloop
    
.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.section .rodata
.Lscale:
    .double 0.2
