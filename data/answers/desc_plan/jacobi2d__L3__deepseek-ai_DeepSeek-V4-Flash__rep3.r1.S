    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Constants
    .section .rodata
    .align 32
const_0p2:
    .double 0.2, 0.2, 0.2, 0.2

    .text

jacobi2d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Move arguments to callee-saved registers
    movq %rdi, %r12        # r12 = tsteps
    movq %rsi, %rbx        # rbx = n
    movq %rdx, %r13        # r13 = A
    movq %rcx, %r14        # r14 = B

    # Check if n < 3 or tsteps <= 0
    cmpq $3, %rbx
    jl .Ldone
    testq %r12, %r12
    jle .Ldone

    # Compute row stride in bytes: n * 8
    movq %rbx, %r15
    shlq $3, %r15              # r15 = n * 8

    # Compute n-2 for boundary checks
    movq %rbx, %rbp
    subq $2, %rbp              # rbp = n-2

    # Load 0.2 constant into ymm0 (broadcast)
    vbroadcastsd const_0p2(%rip), %ymm0

    # Outer loop over tsteps
    xorq %r11, %r11           # r11 = t counter

.Louter_loop:
    cmpq %r12, %r11
    jge .Ldone

    # Pass 1: A -> B
    movq $1, %r8              # r8 = row index i

.Lrow_loop_B:
    cmpq %rbp, %r8
    jge .Lpass2

    # Compute row start addresses
    movq %r8, %rax
    imulq %r15, %rax          # rax = i * row_stride

    movq %r13, %r9
    addq %rax, %r9            # r9 = &A[i][0]

    movq %r14, %r10
    addq %rax, %r10           # r10 = &B[i][0]

    # Vector part: process 4 elements at a time
    # We need j from 1 to n-2, but vector reads need j-1 and j+3 to be valid
    # So we process j from 1 to n-5 (if n-5 >= 1)
    movq $1, %rcx             # rcx = column j
    movq %rbp, %rax
    subq $3, %rax             # rax = n-5 (last safe j for vector)

    cmpq %rax, %rcx
    jg .Lscalar_tail_B        # if 1 > n-5, all scalar

.Lvector_loop_B:
    # Check if j+3 <= n-2 (i.e., j+4 <= n-1 for right neighbor)
    leaq 3(%rcx), %rdx
    cmpq %rax, %rdx
    jg .Lscalar_tail_B        # if j+3 > n-5, exit vector loop

    # Compute column offset: j * 8
    movq %rcx, %rdx
    shlq $3, %rdx             # rdx = j * 8

    # Load center: A[i][j..j+3]
    movq %r9, %rsi
    addq %rdx, %rsi
    vmovupd (%rsi), %ymm1     # ymm1 = A[i][j..j+3]

    # Load left: A[i][j-1..j+2]
    subq $8, %rsi
    vmovupd (%rsi), %ymm2     # ymm2 = A[i][j-1..j+2]

    # Load right: A[i][j+1..j+4]
    addq $16, %rsi
    vmovupd (%rsi), %ymm3     # ymm3 = A[i][j+1..j+4]

    # Load up: A[i-1][j..j+3]
    movq %r9, %rsi
    addq %rdx, %rsi
    subq %r15, %rsi           # rsi = &A[i-1][j]
    vmovupd (%rsi), %ymm4     # ymm4 = A[i-1][j..j+3]

    # Load down: A[i+1][j..j+3]
    movq %r9, %rsi
    addq %rdx, %rsi
    addq %r15, %rsi           # rsi = &A[i+1][j]
    vmovupd (%rsi), %ymm5     # ymm5 = A[i+1][j..j+3]

    # Sum all five vectors
    vaddpd %ymm2, %ymm1, %ymm6
    vaddpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6

    # Multiply by 0.2
    vmulpd %ymm0, %ymm6, %ymm6

    # Store to B[i][j..j+3]
    movq %r10, %rsi
    addq %rdx, %rsi
    vmovupd %ymm6, (%rsi)

    # Advance j by 4
    addq $4, %rcx
    jmp .Lvector_loop_B

.Lscalar_tail_B:
    # Scalar loop for remaining columns
    cmpq %rbp, %rcx
    jg .Lnext_row_B

.Lscalar_elem_B:
    # Process single element A[i][j]
    movq %rcx, %rdx
    shlq $3, %rdx             # rdx = j * 8

    # Load center
    movq %r9, %rsi
    addq %rdx, %rsi
    movsd (%rsi), %xmm1       # xmm1 = A[i][j]

    # Load left
    subq $8, %rsi
    movsd (%rsi), %xmm2       # xmm2 = A[i][j-1]

    # Load right
    addq $16, %rsi
    movsd (%rsi), %xmm3       # xmm3 = A[i][j+1]

    # Load up
    movq %r9, %rsi
    addq %rdx, %rsi
    subq %r15, %rsi
    movsd (%rsi), %xmm4       # xmm4 = A[i-1][j]

    # Load down
    movq %r9, %rsi
    addq %rdx, %rsi
    addq %r15, %rsi
    movsd (%rsi), %xmm5       # xmm5 = A[i+1][j]

    # Sum
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1

    # Multiply by 0.2
    mulsd const_0p2(%rip), %xmm1

    # Store to B[i][j]
    movq %r10, %rsi
    addq %rdx, %rsi
    movsd %xmm1, (%rsi)

    # Increment j
    incq %rcx
    cmpq %rbp, %rcx
    jle .Lscalar_elem_B

.Lnext_row_B:
    incq %r8
    jmp .Lrow_loop_B

.Lpass2:
    # Pass 2: B -> A
    movq $1, %r8              # r8 = row index i

.Lrow_loop_A:
    cmpq %rbp, %r8
    jge .Lnext_t

    # Compute row start addresses
    movq %r8, %rax
    imulq %r15, %rax          # rax = i * row_stride

    movq %r14, %r9
    addq %rax, %r9            # r9 = &B[i][0]

    movq %r13, %r10
    addq %rax, %r10           # r10 = &A[i][0]

    # Vector part
    movq $1, %rcx             # rcx = column j
    movq %rbp, %rax
    subq $3, %rax             # rax = n-5 (last safe j for vector)

    cmpq %rax, %rcx
    jg .Lscalar_tail_A

.Lvector_loop_A:
    leaq 3(%rcx), %rdx
    cmpq %rax, %rdx
    jg .Lscalar_tail_A

    # Compute column offset: j * 8
    movq %rcx, %rdx
    shlq $3, %rdx             # rdx = j * 8

    # Load center: B[i][j..j+3]
    movq %r9, %rsi
    addq %rdx, %rsi
    vmovupd (%rsi), %ymm1

    # Load left: B[i][j-1..j+2]
    subq $8, %rsi
    vmovupd (%rsi), %ymm2

    # Load right: B[i][j+1..j+4]
    addq $16, %rsi
    vmovupd (%rsi), %ymm3

    # Load up: B[i-1][j..j+3]
    movq %r9, %rsi
    addq %rdx, %rsi
    subq %r15, %rsi
    vmovupd (%rsi), %ymm4

    # Load down: B[i+1][j..j+3]
    movq %r9, %rsi
    addq %rdx, %rsi
    addq %r15, %rsi
    vmovupd (%rsi), %ymm5

    vaddpd %ymm2, %ymm1, %ymm6
    vaddpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm0, %ymm6, %ymm6

    # Store to A[i][j..j+3]
    movq %r10, %rsi
    addq %rdx, %rsi
    vmovupd %ymm6, (%rsi)

    addq $4, %rcx
    jmp .Lvector_loop_A

.Lscalar_tail_A:
    cmpq %rbp, %rcx
    jg .Lnext_row_A

.Lscalar_elem_A:
    movq %rcx, %rdx
    shlq $3, %rdx             # rdx = j * 8

    # Load center
    movq %r9, %rsi
    addq %rdx, %rsi
    movsd (%rsi), %xmm1

    # Load left
    subq $8, %rsi
    movsd (%rsi), %xmm2

    # Load right
    addq $16, %rsi
    movsd (%rsi), %xmm3

    # Load up
    movq %r9, %rsi
    addq %rdx, %rsi
    subq %r15, %rsi
    movsd (%rsi), %xmm4

    # Load down
    movq %r9, %rsi
    addq %rdx, %rsi
    addq %r15, %rsi
    movsd (%rsi), %xmm5

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd const_0p2(%rip), %xmm1

    # Store to A[i][j]
    movq %r10, %rsi
    addq %rdx, %rsi
    movsd %xmm1, (%rsi)

    incq %rcx
    cmpq %rbp, %rcx
    jle .Lscalar_elem_A

.Lnext_row_A:
    incq %r8
    jmp .Lrow_loop_A

.Lnext_t:
    incq %r11
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size jacobi2d, .-jacobi2d
