# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# void jacobi2d(long tsteps, long n, double *A, double *B)

    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 16
    .p2align 4
L_const_02:
    .quad 0x3FC999999999999A   # 0.2 as double
    .quad 0x3FC999999999999A   # 0.2 as double

    .section .text

jacobi2d:
    # Push callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    # %rdi = tsteps -> %r12
    # %rsi = n      -> %r14 (we will store n-1 here for bounds, but need n for stride)
    # %rdx = A      -> %rbx
    # %rcx = B      -> %rbp

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r14          # r14 = n (we will modify this to n-1 shortly)
    movq    %rdx, %rbx          # rbx = A
    movq    %rcx, %rbp          # rbp = B

    # Load constant 0.2, 0.2 into xmm7
    movupd  L_const_02(%rip), %xmm7

    # Check if tsteps <= 0
    testq   %r12, %r12
    jle     L_epilogue

    # Precompute n-1 into r15 for loop bounds (i < n-1, j < n-1)
    decq    %r14                  # r14 is now n-1? No, let's keep n in r14 for stride calculation.
    # Actually, let's keep n in r14.
    # We need bounds i < n-1 and j < n-1.
    # Let's store n-1 in r15.
    movq    %r14, %r15
    decq    %r15                  # r15 = n - 1

    # Outer Loop: while (tsteps > 0)
    # r12 holds tsteps. We will decrement it.
L_time_loop:
    # Pass 1: Update B from A
    # i = 1; i < n - 1; i++
    movq    $1, %r13              # i = 1

L_row_loop_AB:
    cmpq    %r15, %r13
    jge     L_row_done_AB         # If i >= n-1, exit row loop

    # Calculate stride = n * 8
    # r14 = n
    leaq    0(%r14), %rax
    salq    $3, %rax              # rax = n * 8 (stride in bytes)

    # Row offset = i * stride
    imulq   %r13, %rax, %r8       # r8 = i * n * 8

    # Base pointers for row i
    # A_curr = A + r8
    # B_curr = B + r8
    # A_prev = A + r8 - stride
    # A_next = A + r8 + stride

    # Inner Loop: j = 1; j < n - 1; j++
    # We will vectorize by 2 columns.
    movq    $1, %r9               # j = 1

    # Preload pointers for the row
    leaq    (%rbx, %r8), %r10     # r10 = A_curr
    leaq    -(%rax)(%rbx, %r8), %r11 # r11 = A_prev
    leaq    (%rax)(%rbx, %r8), %r12 # Wait, r12 is tsteps. Can't use.
    
    # Let's re-evaluate register usage.
    # Callee saved: rbx, rbp, r12, r13, r14, r15
    # r12 = tsteps
    # r13 = i
    # r14 = n
    # r15 = n-1
    # rbx = A
    # rbp = B
    # 
    # Caller saved available: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # 
    # In L_row_loop_AB:
    # rax = stride (n*8)
    # r8 = row_offset (i*n*8)
    # 
    # We need:
    # A_curr = rbx + r8
    # A_prev = rbx + r8 - rax
    # A_next = rbx + r8 + rax
    # B_curr = rbp + r8
    # 
    # Let's use:
    # r10 = A_curr
    # r11 = A_prev
    # rdi = A_next (rdi is caller saved)
    # rcx = B_curr (rcx is caller saved)
    
    leaq    (%rbx, %r8), %r10     # r10 = A_curr
    leaq    -(%rax)(%rbx, %r8), %r11 # r11 = A_prev
    leaq    (%rax)(%rbx, %r8), %rdi  # rdi = A_next
    leaq    (%rbp, %r8), %rcx     # rcx = B_curr

L_col_loop_AB:
    # Check if we can process 2 columns: j+1 < n-1 => j < n-2
    # n-2 = r15 - 1
    # If j < n-2, we can do SSE2. Else, scalar tail.
    # Condition: j < n - 2
    leaq    1(%r9), %rax          # rax = j + 1
    cmpq    %r15, %rax            # Is j+1 >= n-1?
    jge     L_col_tail_AB         # Yes, go to scalar tail

    # Compute j_offset = j * 8
    # r9 = j
    leaq    0(%r9), %rdx          # rdx = j
    salq    $3, %rdx              # rdx = j * 8

    # Load vectors
    # Center: A[i][j], A[i][j+1] -> [A_curr + j*8, A_curr + (j+1)*8]
    movupd  (%r10, %rdx), %xmm0
    # Left: A[i][j-1], A[i][j]   -> [A_curr + (j-1)*8, A_curr + j*8]
    movupd  -8(%r10, %rdx), %xmm1
    # Right: A[i][j+1], A[i][j+2] -> [A_curr + (j+1)*8, A_curr + (j+2)*8]
    movupd  8(%r10, %rdx), %xmm2
    # Up: A[i-1][j], A[i-1][j+1] -> [A_prev + j*8, A_prev + (j+1)*8]
    movupd  (%r11, %rdx), %xmm3
    # Down: A[i+1][j], A[i+1][j+1] -> [A_next + j*8, A_next + (j+1)*8]
    movupd  (%rdi, %rdx), %xmm4

    # Sum
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0

    # Scale by 0.2
    mulpd   %xmm7, %xmm0

    # Store to B[i][j], B[i][j+1]
    movupd  %xmm0, (%rcx, %rdx)

    # j += 2
    addq    $2, %r9
    jmp     L_col_loop_AB

L_col_tail_AB:
    # Handle the last single column if n-2 is odd (so total interior cols is odd)
    # Or if j == n-2.
    # Check if j < n-1 (i.e., j == n-2)
    cmpq    %r15, %r9
    jge     L_row_increment_AB    # If j >= n-1, we are done with this row

    # Scalar calculation for j
    leaq    0(%r9), %rdx          # rdx = j
    salq    $3, %rdx              # rdx = j * 8

    # Load and add
    movsd   (%r10, %rdx), %xmm0   # A[i][j]
    addsd   -8(%r10, %rdx), %xmm0 # A[i][j-1]
    addsd   8(%r10, %rdx), %xmm0  # A[i][j+1]
    addsd   (%r11, %rdx), %xmm0   # A[i-1][j]
    addsd   (%rdi, %rdx), %xmm0   # A[i+1][j]

    # Scale
    mulsd   %xmm7, %xmm0

    # Store
    movsd   %xmm0, (%rcx, %rdx)

L_row_increment_AB:
    incq    %r13
    jmp     L_row_loop_AB

L_row_done_AB:
    # Pass 2: Update A from B
    # Source: B, Dest: A
    movq    $1, %r13              # i = 1

L_row_loop_BA:
    cmpq    %r15, %r13
    jge     L_time_loop_decrement # If i >= n-1, exit to time loop decrement

    # Calculate stride = n * 8
    leaq    0(%r14), %rax
    salq    $3, %rax              # rax = n * 8

    # Row offset = i * stride
    imulq   %r13, %rax, %r8       # r8 = i * n * 8

    # Pointers
    # B_curr = rbp + r8 (Source)
    # B_prev = rbp + r8 - stride (Source)
    # B_next = rbp + r8 + stride (Source)
    # A_curr = rbx + r8 (Dest)
    
    leaq    (%rbp, %r8), %r10     # r10 = B_curr (Source)
    leaq    -(%rax)(%rbp, %r8), %r11 # r11 = B_prev (Source)
    leaq    (%rax)(%rbp, %r8), %rdi  # rdi = B_next (Source)
    leaq    (%rbx, %r8), %rcx     # rcx = A_curr (Dest)

    movq    $1, %r9               # j = 1

L_col_loop_BA:
    leaq    1(%r9), %rax
    cmpq    %r15, %rax
    jge     L_col_tail_BA

    leaq    0(%r9), %rdx
    salq    $3, %rdx              # rdx = j * 8

    # Load from B (Source)
    movupd  (%r10, %rdx), %xmm0   # B[i][j..j+1]
    movupd  -8(%r10, %rdx), %xmm1 # B[i][j-1..j]
    movupd  8(%r10, %rdx), %xmm2  # B[i][j+1..j+2]
    movupd  (%r11, %rdx), %xmm3   # B[i-1][j..j+1]
    movupd  (%rdi, %rdx), %xmm4   # B[i+1][j..j+1]

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0

    mulpd   %xmm7, %xmm0

    # Store to A (Dest)
    movupd  %xmm0, (%rcx, %rdx)

    addq    $2, %r9
    jmp     L_col_loop_BA

L_col_tail_BA:
    cmpq    %r15, %r9
    jge     L_row_increment_BA

    leaq    0(%r9), %rdx
    salq    $3, %rdx

    movsd   (%r10, %rdx), %xmm0   # B[i][j]
    addsd   -8(%r10, %rdx), %xmm0 # B[i][j-1]
    addsd   8(%r10, %rdx), %xmm0  # B[i][j+1]
    addsd   (%r11, %rdx), %xmm0   # B[i-1][j]
    addsd   (%rdi, %rdx), %xmm0   # B[i+1][j]

    mulsd   %xmm7, %xmm0

    movsd   %xmm0, (%rcx, %rdx)   # Store to A[i][j]

L_row_increment_BA:
    incq    %r13
    jmp     L_row_loop_BA

L_time_loop_decrement:
    decq    %r12
    cmpq    $0, %r12
    jg      L_time_loop

L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
