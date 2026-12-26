# x86-64 Linux, System V calling convention
# void heat3d(long tsteps, long n, double *A, double *B)

    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 8
.LC0:
    .double 0.125
.LC1:
    .double 0.25
    .previous

heat3d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A (double*)
    # %rcx = B (double*)
    
    # Check for early return
    testq   %rdi, %rdi
    je      .Lend
    cmpq    $3, %rsi
    jl      .Lend

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers for stability
    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = B

    # Precompute strides
    movq    %r14, %rax
    shlq    $3, %rax            # rax = n * 8
    movq    %rax, %rbp          # rbp = stride_j (n * 8)
    
    movq    %rax, %rax          # reuse rax (n*8)
    imulq   %r14, %rax          # rax = n * n * 8
    movq    %rax, %r11          # r11 = stride_i (n^2 * 8)
    
    # rbx = n - 2 (upper bound for i, j, k in 1..n-2 loop is n-2 inclusive)
    leaq    -2(%r14), %rbx      # rbx = n - 2

    # Outer loop: time steps
    # r15 is the counter
.Ltime_loop:
    # ---------------------------------------------------------
    # Pass 1: Compute B from A
    # For i = 1 to n-2
    #   For j = 1 to n-2
    #     For k = 1 to n-2
    #       B[i][j][k] = 0.25*A[i][j][k] + 0.125*(sum of 6 neighbors of A[i][j][k])
    # ---------------------------------------------------------
    
    movq    $1, %r8             # i = 1
.Li_loop_A:
    movq    $1, %r9             # j = 1
.Lj_loop_A:
    
    # Calculate base addresses for A[i][j][0] and B[i][j][0]
    # A_base = A + (i*n + j)*n
    # Address = A + i*stride_i + j*stride_j
    movq    %r8, %rax
    imulq   %r11, %rax          # rax = i * stride_i
    movq    %r9, %rcx
    imulq   %rbp, %rcx          # rcx = j * stride_j
    addq    %rax, %rcx          # rcx = i*stride_i + j*stride_j
    
    leaq    (%r12, %rcx, 1), %rdx  # rdx = A_base for this i,j (points to A[i][j][0])
    leaq    (%r13, %rcx, 1), %rdi  # rdi = B_base for this i,j (points to B[i][j][0])
    
    # Scalar k loop for A to B
    # rdx = A_base
    # rdi = B_base
    # r14 = n
    # rbx = n-2
    # rbp = stride_j
    # r11 = stride_i
    
    movq    $1, %r10            # r10 = k
.Lk_scalar_A:
    cmpq    %rbx, %r10
    ja      .Lk_done_A
    
    # offset = k * 8
    movq    %r10, %rax
    shlq    $3, %rax            # rax = k*8
    
    # Addresses
    # A_k   = A_base + k*8
    # A_km1 = A_base + k*8 - 8
    # A_kp1 = A_base + k*8 + 8
    # A_jm1 = A_base + k*8 - stride_j
    # A_jp1 = A_base + k*8 + stride_j
    # A_im1 = A_base + k*8 - stride_i
    # A_ip1 = A_base + k*8 + stride_i
    
    movsd   (%rdx,%rax), %xmm0    # A_k
    movsd   -8(%rdx,%rax), %xmm1  # A_k-1
    movsd   8(%rdx,%rax), %xmm2   # A_k+1
    
    # J neighbors
    leaq    (%rdx,%rax), %rcx
    subq    %rbp, %rcx
    movsd   (%rcx), %xmm3         # A_j-1
    
    leaq    (%rdx,%rax), %rcx
    addq    %rbp, %rcx
    movsd   (%rcx), %xmm4         # A_j+1
    
    # I neighbors
    leaq    (%rdx,%rax), %rcx
    subq    %r11, %rcx
    movsd   (%rcx), %xmm5         # A_i-1
    
    leaq    (%rdx,%rax), %rcx
    addq    %r11, %rcx
    movsd   (%rcx), %xmm6         # A_i+1
    
    # Compute: 0.25*Ak + 0.125*(sum)
    # Sum = Ak_m1 + Ak_p1 + Aj_m1 + Aj_p1 + Ai_m1 + Ai_p1
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6          # xmm6 = Sum
    
    mulsd   .LC1(%rip), %xmm0     # 0.25 * Ak
    mulsd   .LC0(%rip), %xmm6     # 0.125 * Sum
    addsd   %xmm6, %xmm0          # Result
    
    # Store to B
    movsd   %xmm0, (%rdi,%rax)
    
    incq    %r10
    jmp     .Lk_scalar_A
.Lk_done_A:
    
    # Next j
    incq    %r9
    cmpq    %rbx, %r9
    jle     .Lj_loop_A
    
    # Next i
    incq    %r8
    cmpq    %rbx, %r8
    jle     .Li_loop_A

    # ---------------------------------------------------------
    # Pass 2: Compute A from B
    # ---------------------------------------------------------
    
    movq    $1, %r8             # i = 1
.Li_loop_B:
    movq    $1, %r9             # j = 1
.Lj_loop_B:
    
    # Calculate base addresses for B[i][j][0] and A[i][j][0]
    movq    %r8, %rax
    imulq   %r11, %rax          # i * stride_i
    movq    %r9, %rcx
    imulq   %rbp, %rcx          # j * stride_j
    addq    %rax, %rcx          # offset
    
    leaq    (%r13, %rcx, 1), %rdx  # rdx = B_base (Source)
    leaq    (%r12, %rcx, 1), %rdi  # rdi = A_base (Dest)
    
    # k loop
    movq    $1, %r10            # k = 1
.Lk_scalar_B:
    cmpq    %rbx, %r10
    ja      .Lk_done_B
    
    movq    %r10, %rax
    shlq    $3, %rax            # rax = k*8
    
    # Load from B (rdx)
    movsd   (%rdx,%rax), %xmm0    # B_k
    movsd   -8(%rdx,%rax), %xmm1  # B_k-1
    movsd   8(%rdx,%rax), %xmm2   # B_k+1
    
    leaq    (%rdx,%rax), %rcx
    subq    %rbp, %rcx
    movsd   (%rcx), %xmm3         # B_j-1
    
    leaq    (%rdx,%rax), %rcx
    addq    %rbp, %rcx
    movsd   (%rcx), %xmm4         # B_j+1
    
    leaq    (%rdx,%rax), %rcx
    subq    %r11, %rcx
    movsd   (%rcx), %xmm5         # B_i-1
    
    leaq    (%rdx,%rax), %rcx
    addq    %r11, %rcx
    movsd   (%rcx), %xmm6         # B_i+1
    
    # Compute
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6          # Sum
    
    mulsd   .LC1(%rip), %xmm0     # 0.25 * Bk
    mulsd   .LC0(%rip), %xmm6     # 0.125 * Sum
    addsd   %xmm6, %xmm0          # Result
    
    # Store to A (rdi)
    movsd   %xmm0, (%rdi,%rax)
    
    incq    %r10
    jmp     .Lk_scalar_B
.Lk_done_B:
    
    incq    %r9
    cmpq    %rbx, %r9
    jle     .Lj_loop_B
    
    incq    %r8
    cmpq    %rbx, %r8
    jle     .Li_loop_B
    
    # Decrement tsteps
    decq    %r15
    testq   %r15, %r15
    jne     .Ltime_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d
