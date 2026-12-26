    .section .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 16
.Lc02:
    .quad 0x3FCA666666666666    # 0.2

    .section .text

jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save A and B to callee-saved registers
    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %r13      # r13 = B

    # Check for early exit: tsteps < 1 or n < 3
    cmpq    $1, %rdi
    jl      .Lexit
    cmpq    $3, %rsi
    jl      .Lexit

    # Compute row stride in bytes: n * 8
    movq    %rsi, %r8
    imulq   $8, %r8, %r8    # r8 = n * 8 (row stride)

    # m = n - 2 (number of interior columns/rows)
    movq    %rsi, %r9
    subq    $2, %r9         # r9 = m

    # V_count = m / 4, Rem = m % 4
    movq    %r9, %r10
    sarq    $2, %r10        # r10 = V_count
    andq    $3, %r9         # r9 = Rem

    # Load constant 0.2 into ymm6
    leaq    .Lc02(%rip), %rax
    vbroadcastsd (%rax), %ymm6

    # Outer loop: tsteps times
    movq    %rdi, %rax      # rax = time step counter

.Ltime_loop:
    # === Pass 1: A -> B ===
    # Initialize pointers for i=1
    movq    %r12, %r14      # A_up = A (row 0)
    leaq    (%r12, %r8), %r15     # A_curr = A + stride (row 1)
    leaq    (%r12, %r8, 2), %rbx  # A_down = A + 2*stride (row 2)
    leaq    (%r13, %r8), %rdx     # B_curr = B + stride (row 1)

    # Row loop: iterate m times
    movq    %r9, %rcx       # rcx = m (row counter)
.Lpass1_row_loop:
    # Process columns for this row
    # j starts at 1
    movq    $1, %r11        # r11 = j

    # Vectorized part
    movq    %r10, %rbp      # rbp = V_count
.Lpass1_vec:
    # Load left: A_curr + (j-1)*8
    leaq    (%r15, %r11, 8), %rax
    subq    $8, %rax
    vmovupd (%rax), %ymm0

    # Load center: A_curr + j*8
    leaq    (%r15, %r11, 8), %rax
    vmovupd (%rax), %ymm1

    # Load right: A_curr + (j+1)*8
    leaq    (%r15, %r11, 8), %rax
    addq    $8, %rax
    vmovupd (%rax), %ymm2

    # Load up: A_up + j*8
    leaq    (%r14, %r11, 8), %rax
    vmovupd (%rax), %ymm3

    # Load down: A_down + j*8
    leaq    (%rbx, %r11, 8), %rax
    vmovupd (%rax), %ymm4

    # Sum and scale
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5

    # Store to B_curr + j*8
    leaq    (%rdx, %r11, 8), %rax
    vmovupd %ymm5, (%rax)

    # Next vector
    addq    $4, %r11
    decq    %rbp
    jnz     .Lpass1_vec

    # Scalar part
    movq    %r9, %rbp       # rbp = Rem
.Lpass1_scalar:
    # r11 is current j
    # Load 5 values
    leaq    (%r15, %r11, 8), %rax   # A_curr + j*8
    movsd   -8(%rax), %xmm0         # A[j-1]
    movsd   (%rax), %xmm1           # A[j]
    movsd   8(%rax), %xmm2          # A[j+1]

    leaq    (%r14, %r11, 8), %rax   # A_up + j*8
    movsd   (%rax), %xmm3           # A_up[j]

    leaq    (%rbx, %r11, 8), %rax   # A_down + j*8
    movsd   (%rax), %xmm4           # A_down[j]

    # Sum
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1

    # Multiply by 0.2
    # Use the low 64 bits of ymm6? No, ymm6 is 256-bit.
    # We can move the low 128 bits to xmm5?
    # Or just load from memory again.
    movsd   .Lc02(%rip), %xmm5
    mulsd   %xmm5, %xmm1

    # Store
    leaq    (%rdx, %r11, 8), %rax
    movsd   %xmm1, (%rax)

    addq    $1, %r11
    decq    %rbp
    jnz     .Lpass1_scalar

    # Update pointers for next row
    movq    %r15, %r14      # A_up = A_curr
    movq    %rbx, %r15      # A_curr = A_down
    addq    %r8, %rbx       # A_down += stride
    addq    %r8, %rdx       # B_curr += stride

    decq    %rcx
    jnz     .Lpass1_row_loop

    # === Pass 2: B -> A ===
    # Initialize pointers for i=1
    movq    %r13, %r14      # B_up = B (row 0)
    leaq    (%r13, %r8), %r15     # B_curr = B + stride (row 1)
    leaq    (%r13, %r8, 2), %rbx  # B_down = B + 2*stride (row 2)
    leaq    (%r12, %r8), %rdx     # A_curr = A + stride (row 1, for writing)

    # Row loop
    movq    %r9, %rcx       # rcx = m
.Lpass2_row_loop:
    movq    $1, %r11        # j = 1

    # Vectorized part
    movq    %r10, %rbp      # rbp = V_count
.Lpass2_vec:
    # Load from B
    leaq    (%r15, %r11, 8), %rax
    subq    $8, %rax
    vmovupd (%rax), %ymm0

    leaq    (%r15, %r11, 8), %rax
    vmovupd (%rax), %ymm1

    leaq    (%r15, %r11, 8), %rax
    addq    $8, %rax
    vmovupd (%rax), %ymm2

    leaq    (%r14, %r11, 8), %rax
    vmovupd (%rax), %ymm3

    leaq    (%rbx, %r11, 8), %rax
    vmovupd (%rax), %ymm4

    # Sum and scale
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5

    # Store to A
    leaq    (%rdx, %r11, 8), %rax
    vmovupd %ymm5, (%rax)

    addq    $4, %r11
    decq    %rbp
    jnz     .Lpass2_vec

    # Scalar part
    movq    %r9, %rbp       # rbp = Rem
.Lpass2_scalar:
    leaq    (%r15, %r11, 8), %rax
    movsd   -8(%rax), %xmm0
    movsd   (%rax), %xmm1
    movsd   8(%rax), %xmm2

    leaq    (%r14, %r11, 8), %rax
    movsd   (%rax), %xmm3

    leaq    (%rbx, %r11, 8), %rax
    movsd   (%rax), %xmm4

    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1

    movsd   .Lc02(%rip), %xmm5
    mulsd   %xmm5, %xmm1

    leaq    (%rdx, %r11, 8), %rax
    movsd   %xmm1, (%rax)

    addq    $1, %r11
    decq    %rbp
    jnz     .Lpass2_scalar

    # Update pointers
    movq    %r15, %r14
    movq    %rbx, %r15
    addq    %r8, %rbx
    addq    %r8, %rdx

    decq    %rcx
    jnz     .Lpass2_row_loop

    # End of time step
    decq    %rax
    jnz     .Ltime_loop

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d
