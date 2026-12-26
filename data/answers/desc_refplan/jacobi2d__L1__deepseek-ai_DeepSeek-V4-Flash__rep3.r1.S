    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2

    .text
jacobi2d:
    pushq   %rbx
    pushq   %r12

    # Load 0.2 into ymm15
    vbroadcastsd .LC0(%rip), %ymm15

    # rdi = 2 * tsteps (half-steps)
    shlq    $1, %rdi

    # rdx = A, rcx = B (we will swap after each half step)
    # rsi = n

    # Main loop over half-steps
.Lhalf_step_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Set up row pointers for current source/dest:
    # r10 = source row 1 (source + 8*n)
    # r11 = dest row 1 (dest + 8*n)
    # rbx = source row 0 (source)
    # r12 = source row 2 (source + 16*n)
    movq    %rsi, %rax
    shlq    $3, %rax            # rax = 8*n
    leaq    (%rdx,%rax), %r10   # source row 1
    leaq    (%rcx,%rax), %r11   # dest row 1
    movq    %rdx, %rbx          # source row 0
    leaq    (%rdx,%rax,2), %r12 # source row 2

    # r8 = row index i = 1
    movq    $1, %r8

    # inner row loop (i from 1 to n-2)
.Lrow_loop:
    # check if i < n-1
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r8
    jge     .Lrow_done

    # Compute vector end: rax = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax           # rax = vector end (first scalar column)

    # r9 = j = 1
    movq    $1, %r9

    # Vector loop (j from 1 to vector_end-1 step 4)
    cmpq    %rax, %r9
    jge     .Lscalar_loop

.Lvector_loop:
    # Load center (row i, j)
    vmovupd (%r10,%r9,8), %ymm0
    # Add left (j-1)
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Add right (j+1)
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Add row i+1 (same j)
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Add row i-1 (same j)
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0
    # Store to dest row i at column j
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector_loop

.Lscalar_loop:
    # Scalar tail: j from vector_end to n-2
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     .Lrow_done

.Lscalar_one:
    # Load center (row i, j)
    movsd   (%r10,%r9,8), %xmm0
    # Add left
    addsd   -8(%r10,%r9,8), %xmm0
    # Add right
    addsd   8(%r10,%r9,8), %xmm0
    # Add row i+1
    addsd   (%r12,%r9,8), %xmm0
    # Add row i-1
    addsd   (%rbx,%r9,8), %xmm0
    # Multiply by 0.2
    mulsd   %xmm15, %xmm0
    # Store
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    cmpq    %rax, %r9
    jl      .Lscalar_one

.Lrow_done:
    # Advance row pointers by 8*n
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r10
    addq    %rax, %r11
    addq    %rax, %rbx
    addq    %rax, %r12
    incq    %r8
    jmp     .Lrow_loop

.Lrow_done_all:
    # Swap source and destination pointers
    xchgq   %rdx, %rcx

    decq    %rdi
    jmp     .Lhalf_step_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
