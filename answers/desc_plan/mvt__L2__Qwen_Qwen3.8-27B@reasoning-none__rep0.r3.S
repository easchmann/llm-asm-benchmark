    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Arguments (System V AMD64 ABI):
    # RDI: n
    # RSI: x1 (double*)
    # RDX: x2 (double*)
    # RCX: y_1 (const double*)
    # R8:  y_2 (const double*)
    # R9:  A (const double*)

    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save arguments in callee-saved / scratch registers
    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %r13   # r13 = x1
    movq    %rdx, %r14   # r14 = x2
    movq    %rcx, %r15   # r15 = y_1
    movq    %r8,  %rbx   # rbx = y_2
    movq    %r9,  %r10   # r10 = A

    # Early exit if n <= 0 (though n >= 1 per spec)
    cmpq    $0, %r12
    jle     .Ldone

    # ------------------------------------------------------------------
    # Pass 1: x1[i] += dot(A_row_i, y_1)
    # ------------------------------------------------------------------
    xorq    %r11, %r11   # r11 = i (outer loop counter)

.Lpass1_outer:
    cmpq    %r12, %r11
    jge     .Lpass2_start

    # Compute pointer to row i of A: A + i * n * 8
    movq    %r11, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %r10, %rax   # rax = &A[i*n]

    # Initialize YMM accumulator to zero
    vpxor   %ymm0, %ymm0, %ymm0

    # Pointers for inner loop
    movq    %r15, %rcx   # rcx = y_1 pointer

    # Number of 4-double vector iterations
    movq    %r12, %rdx
    shrq    $2, %rdx     # rdx = n / 4

.Lp1_vec_loop:
    cmpq    $0, %rdx
    jle     .Lp1_rem

    vmovupd (%rax), %ymm1
    vmovupd (%rcx), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jmp     .Lp1_vec_loop

.Lp1_rem:
    # Remainder: n % 4
    movq    %r12, %r8
    andq    $3, %r8

.Lp1_rem_loop:
    cmpq    $0, %r8
    jle     .Lp1_reduce

    vmovsd  (%rax), %xmm1
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    # Add to lane 0 of ymm0
    vextractf128 $0, %ymm0, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r8
    jmp     .Lp1_rem_loop

.Lp1_reduce:
    # Reduce ymm0 [a, b, c, d] to scalar sum
    # First, add lower and upper 128-bit halves
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %ymm0, %ymm0   # ymm0 = [a+c, b+d, a+c, b+d]
    # Now add the two elements in the lower 128 bits
    vextractf128 $0, %ymm0, %xmm0
    # xmm0 = [a+c, b+d]
    # Add the two doubles
    movhlps %xmm0, %xmm1          # xmm1 = [b+d]
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0 low = a+b+c+d

    # Add to x1[i]
    movq    %r11, %rax
    shlq    $3, %rax
    addq    %r13, %rax            # rax = &x1[i]
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    incq    %r11
    jmp     .Lpass1_outer

    # ------------------------------------------------------------------
    # Pass 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # Implemented as: for each j, x2[i] += A[j*n+i] * y_2[j] for all i
    # ------------------------------------------------------------------
.Lpass2_start:
    xorq    %r11, %r11   # r11 = j

.Lpass2_outer:
    cmpq    %r12, %r11
    jge     .Ldone

    # Load and broadcast y_2[j]
    movq    %rbx, %rax
    movq    %r11, %rcx
    shlq    $3, %rcx
    addq    %rax, %rcx            # rcx = &y_2[j]
    vbroadcastsd (%rcx), %ymm1

    # Pointer to row j of A
    movq    %r11, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %r10, %rax            # rax = &A[j*n]

    # x2 pointer
    movq    %r14, %rcx

    # Vector loop over i
    movq    %r12, %rdx
    shrq    $2, %rdx

.Lp2_vec_loop:
    cmpq    $0, %rdx
    jle     .Lp2_rem

    vmovupd (%rax), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jmp     .Lp2_vec_loop

.Lp2_rem:
    movq    %r12, %r8
    andq    $3, %r8

.Lp2_rem_loop:
    cmpq    $0, %r8
    jle     .Lp2_next_j

    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rcx), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r8
    jmp     .Lp2_rem_loop

.Lp2_next_j:
    incq    %r11
    jmp     .Lpass2_outer

.Ldone:
    # Restore callee-saved registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
