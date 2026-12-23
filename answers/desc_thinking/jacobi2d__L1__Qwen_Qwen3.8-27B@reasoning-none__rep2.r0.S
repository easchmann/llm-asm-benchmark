    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r9
    pushq   %r8
    pushq   %rsi
    pushq   %rdi
    movq    %rsp, %rsp
    andq    $-32, %rsp

    # Arguments: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    movq    %rdi, %r15      # tsteps
    movq    %rsi, %r14      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r12      # B

    # If n < 3, nothing to do (but problem says n >= 3)
    cmpq    $3, %r14
    jl      .Ldone

    # Precompute the constant 0.2
    movsd   .L02(%rip), %xmm0
    # We'll reload as needed

    # tsteps loop
.Ltstep:
    movq    %r15, %rax      # rax = remaining tsteps

    # Pass 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # i from 1 to n-2, j from 1 to n-2

    movq    %r14, %rcx      # rcx = n
    decq    %rcx            # rcx = n-1, so i goes from 1 to n-2 (i < n-1)
    # i starts at 1
    movq    $1, %r8         # i = 1
    cmpq    %rcx, %r8
    jge     .Lpass1_done

    # Precompute A base + i*n for current i
    # A[i][j] = A + i*n + j
    # Let's compute row_base_A = A + i*n
    # We'll update it as i increments

    # For i=1: row_A = A + 1*n
    # A[i-1][j] = A[0][j] = A + j
    # A[i+1][j] = A[2][j] = A + 2*n + j

.Lpass1_i:
    # Current i is in %r8
    # Compute row pointers:
    # A_curr  = A + i*n
    # A_above = A + (i-1)*n
    # A_below = A + (i+1)*n

    # Use 64-bit index
    # A + i*n
    movq    %r8, %rax
    imulq   %r14, %rax      # rax = i * n
    leaq    (%r13, %rax), %rbx   # rbx = A + i*n
    # A + (i-1)*n
    movq    %r8, %rax
    decq    %rax
    imulq   %r14, %rax
    leaq    (%r13, %rax), %r9     # r9 = A + (i-1)*n
    # A + (i+1)*n
    movq    %r8, %rax
    incq    %rax
    imulq   %r14, %rax
    leaq    (%r13, %rax), %r11    # r11 = A + (i+1)*n

    # j from 1 to n-2
    movq    $1, %rsi        # j = 1
    cmpq    %rcx, %rsi      # rcx = n-1, so j < n-1 means j <= n-2
    jge     .Lpass1_next_i

.Lpass1_j:
    # j in %rsi
    # Load 5 values
    # A[i][j]     = rbx + j*8
    # A[i][j-1]   = rbx + (j-1)*8
    # A[i][j+1]   = rbx + (j+1)*8
    # A[i-1][j]   = r9 + j*8
    # A[i+1][j]   = r11 + j*8

    movsd   (%rbx, %rsi, 8), %xmm0    # A[i][j]
    movsd   8(%rbx, %rsi, 8), %xmm1   # A[i][j+1]
    # A[i][j-1]: rbx + (j-1)*8 = rbx + j*8 - 8
    subq    $1, %rax                  # rax = j-1... wait, rax is not preserved. Let me use a different approach.

    # Let me reload carefully.
    # Save j in rsi
    # A[i][j-1] = rbx + (rsi-1)*8
    # Compute offset
    movq    %rsi, %rax
    decq    %rax
    movsd   (%rbx, %rax, 8), %xmm2    # A[i][j-1]
    # A[i][j+1] = rbx + (rsi+1)*8
    movq    %rsi, %rax
    incq    %rax
    movsd   (%rbx, %rax, 8), %xmm1    # A[i][j+1] (reload, we lost it)
    # A[i-1][j] = r9 + j*8
    movsd   (%r9, %rsi, 8), %xmm3     # A[i-1][j]
    # A[i+1][j] = r11 + j*8
    movsd   (%r11, %rsi, 8), %xmm4    # A[i+1][j]

    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   .L02(%rip), %xmm5
    mulsd   %xmm5, %xmm0

    # Store to B[i][j]
    # B + i*n + j
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r12, %rax, 8), %rax    # rax = B + i*n
    movsd   %xmm0, (%rax, %rsi, 8)   # B[i][j]

    # Next j
    incq    %rsi
    cmpq    %rcx, %rsi
    jl      .Lpass1_j

.Lpass1_next_i:
    incq    %r8
    cmpq    %rcx, %r8
    jl      .Lpass1_i

.Lpass1_done:

    # Pass 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # i from 1 to n-2, j from 1 to n-2

    movq    %r14, %rcx      # rcx = n
    decq    %rcx            # rcx = n-1
    movq    $1, %r8         # i = 1
    cmpq    %rcx, %r8
    jge     .Lpass2_done

.Lpass2_i:
    # B_curr  = B + i*n
    # B_above = B + (i-1)*n
    # B_below = B + (i+1)*n
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r12, %rax), %rbx   # rbx = B + i*n
    movq    %r8, %rax
    decq    %rax
    imulq   %r14, %rax
    leaq    (%r12, %rax), %r9    # r9 = B + (i-1)*n
    movq    %r8, %rax
    incq    %rax
    imulq   %r14, %rax
    leaq    (%r12, %rax), %r11   # r11 = B + (i+1)*n

    movq    $1, %rsi
    cmpq    %rcx, %rsi
    jge     .Lpass2_next_i

.Lpass2_j:
    # B[i][j]     = rbx + j*8
    # B[i][j-1]   = rbx + (j-1)*8
    # B[i][j+1]   = rbx + (j+1)*8
    # B[i-1][j]   = r9 + j*8
    # B[i+1][j]   = r11 + j*8
    movsd   (%rbx, %rsi, 8), %xmm0    # B[i][j]
    movq    %rsi, %rax
    decq    %rax
    movsd   (%rbx, %rax, 8), %xmm2    # B[i][j-1]
    movq    %rsi, %rax
    incq    %rax
    movsd   (%rbx, %rax, 8), %xmm1    # B[i][j+1]
    movsd   (%r9, %rsi, 8), %xmm3     # B[i-1][j]
    movsd   (%r11, %rsi, 8), %xmm4    # B[i+1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    movsd   .L02(%rip), %xmm5
    mulsd   %xmm5, %xmm0

    # Store to A[i][j]
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r13, %rax), %rax        # rax = A + i*n
    movsd   %xmm0, (%rax, %rsi, 8)    # A[i][j]

    incq    %rsi
    cmpq    %rcx, %rsi
    jl      .Lpass2_j

.Lpass2_next_i:
    incq    %r8
    cmpq    %rcx, %r8
    jl      .Lpass2_i

.Lpass2_done:

    # Decrement tsteps
    decq    %r15
    jnz     .Ltstep

.Ldone:
    # Restore stack
    movq    %rsp, %rsp
    andq    $-32, %rsp
    popq    %rdi
    popq    %rsi
    popq    %r8
    popq    %r9
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.L02:
    .double 0.2
