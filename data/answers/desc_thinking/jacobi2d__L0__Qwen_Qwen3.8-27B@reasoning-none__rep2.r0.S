    .file   "jacobi2d.S"
    .globl  jacobi2d
    .type   jacobi2d, @function

    # System V x86-64 calling convention:
    #   %rdi = tsteps
    #   %rsi = n
    #   %rdx = A
    #   %rcx = B
    #
    # We'll use:
    #   %rax, %rbx, %rcx, %rdx, %rsi, %rdi - general registers
    #   %r8 - %r11 - scratch
    #   %xmm0 - %xmm15 - SSE registers
    #   %ymm0 - %ymm15 - AVX registers (if used)
    #
    # We use SSE2 (movsd, addsd, mulsd, etc.) to keep it simple and compatible.

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r12        # r12 = tsteps
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = B

    # constant 0.2 in double: 0x3FC999999999999A
    movsd   .Lconst_0_2, %xmm0

    # Loop over tsteps
.Louter_loop:
    cmpq    $0, %r12
    jle     .Ldone

    # First pass: B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j])
    # i from 1 to n-2
    movq    $1, %rax          # i
.Lpass1_i_loop:
    cmpq    %r13, %rax
    jge     .Lpass2_start     # i >= n-1 means i >= n (since we check i < n-1, i.e., i < r13-1)
    # Actually: i < n-1 means i <= n-2. So we need i < n-1.
    # Let's reload: we want i from 1 to n-2 inclusive, so i < n-1.
    # r13 = n, so n-1 = r13-1. We check i < r13-1.
    lea     (%r13, $-1), %rcx
    cmpq    %rcx, %rax
    jge     .Lpass2_start

    # j from 1 to n-2
    movq    $1, %rbx          # j
.Lpass1_j_loop:
    lea     (%r13, $-1), %rcx
    cmpq    %rcx, %rbx
    jge     .Lpass1_next_i

    # idx = i*n + j
    imulq   %r13, %rax
    addq    %rbx, %rax        # rax = i*n + j

    # Load A[i*n+j]
    movsd   (%r14, %rax, 1), %xmm1
    # Load A[i*n+j-1]
    lea     (%rax, $-1), %rdx
    movsd   (%r14, %rdx, 1), %xmm2
    # Load A[i*n+j+1]
    lea     (%rax, $1), %rdx
    movsd   (%r14, %rdx, 1), %xmm3
    # Load A[(i+1)*n+j] = A[(i*n+j) + n]
    lea     (%rax, %r13), %rdx
    movsd   (%r14, %rdx, 1), %xmm4
    # Load A[(i-1)*n+j] = A[(i*n+j) - n]
    lea     (%rax, -%r13), %rdx
    movsd   (%r14, %rdx, 1), %xmm5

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
    # Second pass: A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i+1)*n+j] + B[(i-1)*n+j])
    movq    $1, %rax          # i
.Lpass2_i_loop:
    lea     (%r13, $-1), %rcx
    cmpq    %rcx, %rax
    jge     .Linner_done

    movq    $1, %rbx          # j
.Lpass2_j_loop:
    lea     (%r13, $-1), %rcx
    cmpq    %rcx, %rbx
    jge     .Lpass2_next_i

    # idx = i*n + j
    imulq   %r13, %rax
    addq    %rbx, %rax        # rax = i*n + j

    # Load B[i*n+j]
    movsd   (%r15, %rax, 1), %xmm1
    # Load B[i*n+j-1]
    lea     (%rax, $-1), %rdx
    movsd   (%r15, %rdx, 1), %xmm2
    # Load B[i*n+j+1]
    lea     (%rax, $1), %rdx
    movsd   (%r15, %rdx, 1), %xmm3
    # Load B[(i+1)*n+j] = B[(i*n+j) + n]
    lea     (%rax, %r13), %rdx
    movsd   (%r15, %rdx, 1), %xmm4
    # Load B[(i-1)*n+j] = B[(i*n+j) - n]
    lea     (%rax, -%r13), %rdx
    movsd   (%r15, %rdx, 1), %xmm5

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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lconst_0_2:
    .value  .Lconst_0_2, 0x3FC999999999999A
    .size   .Lconst_0_2, 8

    .size   jacobi2d, .-jacobi2d
