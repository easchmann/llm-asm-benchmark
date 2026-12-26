    .file   "jacobi2d.S"
    .globl  jacobi2d
    .type   jacobi2d, @function

# System V x86-64 calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Load arguments
    movq    %rdi, %r12        # r12 = tsteps
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = B

    # constant 0.2 in double
    movsd   .Lconst_0_2(%rip), %xmm0

    # Loop over tsteps
.Louter_loop:
    cmpq    $0, %r12
    jle     .Ldone

    # Precompute n-1 for bounds checks
    leaq    -1(%r13), %r8     # r8 = n - 1

    # First pass: B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
    #                                      + A[(i+1)*n+j] + A[(i-1)*n+j])
    movq    $1, %rax          # i
.Lpass1_i_loop:
    cmpq    %r8, %rax
    jge     .Lpass2_start     # i >= n-1 means done

    # j from 1 to n-2
    movq    $1, %rbx          # j
.Lpass1_j_loop:
    cmpq    %r8, %rbx
    jge     .Lpass1_next_i    # j >= n-1 means done

    # idx = i*n + j
    imulq   %r13, %rax
    addq    %rbx, %rax        # rax = i*n + j

    # Load A[i*n+j]
    movsd   (%r14, %rax, 1), %xmm1

    # Load A[i*n+j-1]
    leaq    -1(%rax), %r9
    movsd   (%r14, %r9, 1), %xmm2

    # Load A[i*n+j+1]
    leaq    1(%rax), %r9
    movsd   (%r14, %r9, 1), %xmm3

    # Load A[(i+1)*n+j] = A[(i*n+j) + n]
    leaq    (%rax, %r13, 1), %r9
    movsd   (%r14, %r9, 1), %xmm4

    # Load A[(i-1)*n+j] = A[(i*n+j) - n]
    leaq    (%rax, %r13, -1), %r9
    movsd   (%r14, %r9, 1), %xmm5

    # Sum: A[i*n+j] + A[i*n+j-1]
    addsd   %xmm2, %xmm1
    # + A[i*n+j+1]
    addsd   %xmm3, %xmm1
    # + A[(i+1)*n+j]
    addsd   %xmm4, %xmm1
    # + A[(i-1)*n+j]
    addsd   %xmm5, %xmm1
    # * 0.2
    mulsd   %xmm0, %xmm1

    # Store to B[i*n+j]
    movsd   %xmm1, (%r15, %rax, 1)

    # Increment j
    incq    %rbx
    jmp     .Lpass1_j_loop
.Lpass1_next_i:
    incq    %rax
    jmp     .Lpass1_i_loop

.Lpass2_start:
    # Second pass: A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1]
    #                                      + B[(i+1)*n+j] + B[(i-1)*n+j])
    movq    $1, %rax          # i
.Lpass2_i_loop:
    cmpq    %r8, %rax
    jge     .Linner_done      # i >= n-1 means done

    # j from 1 to n-2
    movq    $1, %rbx          # j
.Lpass2_j_loop:
    cmpq    %r8, %rbx
    jge     .Lpass2_next_i    # j >= n-1 means done

    # idx = i*n + j
    imulq   %r13, %rax
    addq    %rbx, %rax        # rax = i*n + j

    # Load B[i*n+j]
    movsd   (%r15, %rax, 1), %xmm1

    # Load B[i*n+j-1]
    leaq    -1(%rax), %r9
    movsd   (%r15, %r9, 1), %xmm2

    # Load B[i*n+j+1]
    leaq    1(%rax), %r9
    movsd   (%r15, %r9, 1), %xmm3

    # Load B[(i+1)*n+j] = B[(i*n+j) + n]
    leaq    (%rax, %r13, 1), %r9
    movsd   (%r15, %r9, 1), %xmm4

    # Load B[(i-1)*n+j] = B[(i*n+j) - n]
    leaq    (%rax, %r13, -1), %r9
    movsd   (%r15, %r9, 1), %xmm5

    # Sum
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    # * 0.2
    mulsd   %xmm0, %xmm1

    # Store to A[i*n+j]
    movsd   %xmm1, (%r14, %rax, 1)

    incq    %rbx
    jmp     .Lpass2_j_loop
.Lpass2_next_i:
    incq    %rax
    jmp     .Lpass2_i_loop

.Linner_done:
    # Decrement tsteps
    decq    %r12
    jmp     .Louter_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lconst_0_2:
    .double 0.2

    .size   jacobi2d, .-jacobi2d
