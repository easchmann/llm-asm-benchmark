    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Map arguments to callee-saved/working registers
    movq    %rdi, %r15      # r15 = tsteps
    movq    %rsi, %r14      # r14 = n
    movq    %rdx, %rbx      # rbx = A_base
    movq    %rcx, %r12      # r12 = B_base

    # Initialize 1/3.0 constant in ymm0
    # 1/3.0 = 0x3FF5555555555555
    movabs  $0x3FF5555555555555, %r8
    movq    %r8, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # M = n - 2 (number of interior points)
    movq    %r14, %r13
    subq    $2, %r13                     # r13 = M

    # If M <= 0, skip to epilogue (though n>=3 so M>=1)
    cmpq    $0, %r13
    jle     .L_end

outer_loop:
    # --- Phase 1: Compute B from A ---
    # rdi = pointer to A[0]
    # rsi = pointer to B[0]
    movq    %rbx, %rdi
    movq    %r12, %rsi

    # rdx = number of vector iterations (4 doubles each)
    # r9  = number of scalar iterations remaining
    movq    %r13, %rdx
    shrq    $2, %rdx                     # rdx = M / 4
    movq    %r13, %r9
    andq    $3, %r9                      # r9 = M % 4

    # Vector loop: process 4 elements at a time
    # We process i such that i, i+1, i+2, i+3 are all in [1, n-2]
    # rdi points to A[i-1] for the first element of the chunk
    # For the first chunk, i=1, so rdi = A[0]
    # V0 = A[i-1 .. i+2] -> load from rdi
    # V1 = A[i .. i+3]   -> load from rdi+8
    # V2 = A[i+1 .. i+4] -> load from rdi+16
    # Store to B[i .. i+3] -> store to rsi+8
    testq   %rdx, %rdx
    je      .L_phase1_scalar

.L_phase1_vec:
    vmovupd (%rdi), %ymm1
    vmovupd 8(%rdi), %ymm2
    vmovupd 16(%rdi), %ymm3

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, 8(%rsi)

    addq    $32, %rdi
    addq    $32, %rsi

    decq    %rdx
    jne     .L_phase1_vec

    jmp     .L_phase1_after_vec

.L_phase1_scalar:
    # Scalar tail for Phase 1
    # rdi points to A[i-1], rsi points to B[i-1]
    testq   %r9, %r9
    je      .L_phase1_after_vec

.L_phase1_scalar_loop:
    movsd   (%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   16(%rdi), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, 8(%rsi)

    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r9
    jne     .L_phase1_scalar_loop

.L_phase1_after_vec:
    # --- Phase 2: Compute A from B ---
    # rdi = pointer to B[0]
    # rsi = pointer to A[0]
    movq    %r12, %rdi
    movq    %rbx, %rsi

    movq    %r13, %rdx
    shrq    $2, %rdx                     # rdx = M / 4
    movq    %r13, %r9
    andq    $3, %r9                      # r9 = M % 4

    testq   %rdx, %rdx
    je      .L_phase2_scalar

.L_phase2_vec:
    vmovupd (%rdi), %ymm1
    vmovupd 8(%rdi), %ymm2
    vmovupd 16(%rdi), %ymm3

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, 8(%rsi)

    addq    $32, %rdi
    addq    $32, %rsi

    decq    %rdx
    jne     .L_phase2_vec

    jmp     .L_phase2_after_vec

.L_phase2_scalar:
    # Scalar tail for Phase 2
    # rdi points to B[i-1], rsi points to A[i-1]
    testq   %r9, %r9
    je      .L_phase2_after_vec

.L_phase2_scalar_loop:
    movsd   (%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   16(%rdi), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, 8(%rsi)

    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r9
    jne     .L_phase2_scalar_loop

.L_phase2_after_vec:
    # Decrement tsteps
    decq    %r15
    jne     outer_loop

.L_end:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d
