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
    push   %rbp
    
    # Save original arguments
    mov    %rdi, %r14        # r14 = tsteps
    mov    %rsi, %r15        # r15 = n
    mov    %rdx, %r12        # r12 = A
    mov    %rcx, %r13        # r13 = B
    
    # Compute n-1 for boundary checks
    mov    %r15, %rbp
    dec    %rbp              # rbp = n-1
    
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
    
    # Process rows i=1 to n-2 (inclusive)
    mov    $1, %r10          # i = 1
    
.LrowB:
    cmp    %rbp, %r10
    jge    .LdoneB           # i >= n-1, stop
    
    # Compute row pointers for A
    # A_cur = A + i*n
    mov    %r10, %r11
    imul   %r15, %r11        # r11 = i*n
    lea    (%r12,%r11,8), %rdx    # rdx = A + i*n (current row)
    
    # A_prev = A_cur - n*8
    mov    %rdx, %rdi
    mov    %r15, %rax
    shl    $3, %rax          # n*8
    sub    %rax, %rdi        # rdi = A + (i-1)*n (previous row)
    
    # A_next = A_cur + n*8
    mov    %rdx, %rbp_orig
    # use a separate register for next row
    mov    %rdx, %r9
    add    %rax, %r9         # r9 = A + (i+1)*n (next row)
    
    # Compute B row pointer: B_cur = B + i*n
    lea    (%r13,%r11,8), %rcx    # rcx = B + i*n (current row for B)
    
    # Process columns j=1 to n-2
    mov    $1, %r8           # j = 1
    
.LcolB:
    cmp    %rbp, %r8
    jge    .LnextBrow        # j >= n-1, next row
    
    # Load A values
    movsd  (%rdx,%r8,8), %xmm0   # A[i][j]
    movsd  -8(%rdx,%r8,8), %xmm1 # A[i][j-1]
    movsd  8(%rdx,%r8,8), %xmm2  # A[i][j+1]
    movsd  (%r9,%r8,8), %xmm3    # A[i+1][j]
    movsd  (%rdi,%r8,8), %xmm4   # A[i-1][j]
    
    # Add all 5 values
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd  %xmm6, %xmm0
    
    # Store to B
    movsd  %xmm0, (%rcx,%r8,8)
    
    inc    %r8
    jmp    .LcolB
    
.LnextBrow:
    inc    %r10                # i++
    jmp    .LrowB
    
.LdoneB:
    
    # ============================================================
    # Phase 2: Compute A from B
    # A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # ============================================================
    
    # Process rows i=1 to n-2 (inclusive)
    mov    $1, %r10          # i = 1
    
.LrowA:
    cmp    %rbp, %r10
    jge    .LdoneA           # i >= n-1, stop
    
    # Compute row pointers for B
    # B_cur = B + i*n
    mov    %r10, %r11
    imul   %r15, %r11        # r11 = i*n
    lea    (%r13,%r11,8), %rdx    # rdx = B + i*n (current row)
    
    # B_prev = B_cur - n*8
    mov    %rdx, %rdi
    mov    %r15, %rax
    shl    $3, %rax          # n*8
    sub    %rax, %rdi        # rdi = B + (i-1)*n (previous row)
    
    # B_next = B_cur + n*8
    mov    %rdx, %r9
    add    %rax, %r9         # r9 = B + (i+1)*n (next row)
    
    # Compute A row pointer: A_cur = A + i*n
    lea    (%r12,%r11,8), %rcx    # rcx = A + i*n (current row for A)
    
    # Process columns j=1 to n-2
    mov    $1, %r8           # j = 1
    
.LcolA:
    cmp    %rbp, %r8
    jge    .LnextArow        # j >= n-1, next row
    
    # Load B values
    movsd  (%rdx,%r8,8), %xmm0   # B[i][j]
    movsd  -8(%rdx,%r8,8), %xmm1 # B[i][j-1]
    movsd  8(%rdx,%r8,8), %xmm2  # B[i][j+1]
    movsd  (%r9,%r8,8), %xmm3    # B[i+1][j]
    movsd  (%rdi,%r8,8), %xmm4   # B[i-1][j]
    
    # Add all 5 values
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd  %xmm6, %xmm0
    
    # Store to A
    movsd  %xmm0, (%rcx,%r8,8)
    
    inc    %r8
    jmp    .LcolA
    
.LnextArow:
    inc    %r10                # i++
    jmp    .LrowA
    
.LdoneA:
    
    jmp    .Ltloop
    
.Ldone:
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.section .rodata
.Lscale:
    .double 0.2
