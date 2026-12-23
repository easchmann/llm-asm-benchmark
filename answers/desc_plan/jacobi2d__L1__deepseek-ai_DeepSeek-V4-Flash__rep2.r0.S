.globl jacobi2d
.type jacobi2d, @function

.text
.align 16
jacobi2d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Move parameters to callee-saved registers
    movq    %rdi, %r14          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %rbx          # A base pointer
    movq    %rcx, %rbp          # B base pointer

    # Check for valid input
    cmpq    $3, %r13
    jl      .Ldone

    # Compute row stride in bytes: n * 8
    leaq    (%r13,%r13,8), %r15      # r15 = n * 9 (temporary)
    shlq    $3, %r15                 # r15 = n * 72 (wrong, fix this)
    # Correct computation: n << 3 = n * 8
    movq    %r13, %r12
    shlq    $3, %r12                 # r12 = n * 8 (row stride bytes)
    
    # Constant 0.2
    movsd   .Lc02(%rip), %xmm15      # xmm15 = 0.2

    # Loop over timesteps
    movq    %r14, %r10               # tsteps counter
.Ltstep_loop:
    testq   %r10, %r10
    jle     .Ldone_outer
    decq    %r10

    # === Pass 1: B = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) ===
    movq    $1, %r8                  # i = 1
    movq    %r13, %r11
    subq    $2, %r11                 # n-2 (last interior row)
.Lpass1_row_loop:
    # Compute A row start: A + i*n*8
    movq    %r8, %rax
    imulq   %r12, %rax               # i * row_stride
    addq    %rbx, %rax               # A + i*row_stride
    movq    %rax, %rdi               # A_row_ptr

    # Compute B row start: B + i*n*8
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rbp, %rax               # B + i*row_stride
    movq    %rax, %rsi               # B_row_ptr

    # Column loop
    movq    $1, %r9                  # j = 1

    # Number of vector iterations: (n-2) / 4
    movq    %r13, %rcx
    subq    $2, %rcx                 # interior count
    movq    %rcx, %rax
    shrq    $2, %rax                 # floor(count/4)
    jz      .Lpass1_scalar_start     # if zero, go scalar

    movq    %rax, %rdx               # vector loop counter
    xorq    %rcx, %rcx               # vector index offset

.Lpass1_vec_loop:
    # Load A[i][j+offset..j+offset+3]
    movq    %rdi, %rax
    leaq    (%rax,%rcx,8), %rax      # A + (i*row_stride + j+offset)*8
    # Actually we need offset in elements, handle properly below
    # For simplicity, we use byte offsets
    leaq    (%rdi,%rcx,8), %rax      # A_row_ptr + (j+offset)*8
    vmovupd (%rax), %ymm0            # A[i][j+0..3]

    # A[i][j-1+0..3] (left neighbor)
    vmovupd -8(%rax), %ymm1

    # A[i][j+1+0..3] (right neighbor)
    vmovupd 8(%rax), %ymm2

    # A[i-1][j+0..3] (upper neighbor)
    subq    %r12, %rax               # A[i-1] row
    vmovupd (%rax), %ymm3
    addq    %r12, %rax               # restore

    # A[i+1][j+0..3] (lower neighbor)
    addq    %r12, %rax
    vmovupd (%rax), %ymm4
    subq    %r12, %rax               # restore

    # Sum them
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vbroadcastsd %xmm15, %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    # Store to B[i][j+0..3]
    leaq    (%rsi,%rcx,8), %rax      # B_row_ptr + (j+offset)*8
    vmovupd %ymm0, (%rax)

    # Increment offset
    addq    $4, %rcx
    decq    %rdx
    jnz     .Lpass1_vec_loop

.Lpass1_scalar_start:
    # Handle remaining columns (1-3)
    movq    %rcx, %r9                # j = offset (after vector loop)
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r9
    jge     .Lpass1_row_end

.Lpass1_scalar_loop:
    # Compute byte offsets
    movq    %rdi, %rax
    leaq    (%rax,%r9,8), %rax       # A + (i*n + j)*8

    movsd   (%rax), %xmm0            # A[i][j]
    movsd   -8(%rax), %xmm1          # A[i][j-1]
    movsd   8(%rax), %xmm2           # A[i][j+1]

    subq    %r12, %rax
    movsd   (%rax), %xmm3            # A[i-1][j]
    addq    %r12, %rax

    addq    %r12, %rax
    movsd   (%rax), %xmm4            # A[i+1][j]
    subq    %r12, %rax

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    mulsd   %xmm15, %xmm0           # * 0.2

    # Store to B[i][j]
    movq    %rsi, %rax
    leaq    (%rax,%r9,8), %rax
    movsd   %xmm0, (%rax)

    incq    %r9
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r9
    jl      .Lpass1_scalar_loop

.Lpass1_row_end:
    incq    %r8
    cmpq    %r11, %r8
    jle     .Lpass1_row_loop

    # === Pass 2: A = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) ===
    movq    $1, %r8                  # i = 1
.Lpass2_row_loop:
    # Compute B row start
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rbp, %rax               # B + i*row_stride
    movq    %rdi, %rax               # We'll use rdi as temp
    # Actually use rsi for B row, rdi for A row
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rbp, %rax
    movq    %rax, %rsi               # B_row_ptr

    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movq    %rax, %rdi               # A_row_ptr

    # Column loop
    movq    $1, %r9                  # j = 1

    # Vector loop
    movq    %r13, %rcx
    subq    $2, %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    jz      .Lpass2_scalar_start

    movq    %rax, %rdx
    xorq    %rcx, %rcx

.Lpass2_vec_loop:
    # Load B[i][j+0..3]
    movq    %rsi, %rax
    leaq    (%rax,%rcx,8), %rax
    vmovupd (%rax), %ymm0

    vmovupd -8(%rax), %ymm1          # B[i][j-1]
    vmovupd 8(%rax), %ymm2           # B[i][j+1]

    subq    %r12, %rax
    vmovupd (%rax), %ymm3            # B[i-1][j]
    addq    %r12, %rax

    addq    %r12, %rax
    vmovupd (%rax), %ymm4            # B[i+1][j]
    subq    %r12, %rax

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vbroadcastsd %xmm15, %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    # Store to A
    movq    %rdi, %rax
    leaq    (%rax,%rcx,8), %rax
    vmovupd %ymm0, (%rax)

    addq    $4, %rcx
    decq    %rdx
    jnz     .Lpass2_vec_loop

.Lpass2_scalar_start:
    movq    %rcx, %r9
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r9
    jge     .Lpass2_row_end

.Lpass2_scalar_loop:
    movq    %rsi, %rax
    leaq    (%rax,%r9,8), %rax
    movsd   (%rax), %xmm0            # B[i][j]
    movsd   -8(%rax), %xmm1
    movsd   8(%rax), %xmm2

    subq    %r12, %rax
    movsd   (%rax), %xmm3
    addq    %r12, %rax

    addq    %r12, %rax
    movsd   (%rax), %xmm4
    subq    %r12, %rax

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movq    %rdi, %rax
    leaq    (%rax,%r9,8), %rax
    movsd   %xmm0, (%rax)

    incq    %r9
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %r9
    jl      .Lpass2_scalar_loop

.Lpass2_row_end:
    incq    %r8
    cmpq    %r11, %r8
    jle     .Lpass2_row_loop

    # Next timestep
    jmp     .Ltstep_loop

.Ldone_outer:
    # Restore callee-saved registers
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

.Ldone:
    # Restore and return (shouldn't happen with n>=3)
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

.section .rodata
.align 8
.Lc02:
    .double 0.2

.size jacobi2d, .-jacobi2d
