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
    movsd   $0x3FF1555555555555, %xmm0  # 1/3.0 in double precision
    vmovddup %xmm0, %ymm0               # broadcast to ymm0

    # M = n - 2 (number of interior points)
    movq    %r14, %r13
    subq    $2, %r13                     # r13 = M

    # If M <= 0, skip to epilogue (though n>=3 so M>=1)
    cmpq    $0, %r13
    jle     .L_end

outer_loop:
    # --- Phase 1: Compute B from A ---
    # ptr_src_minus -> A[0] (rdi)
    # ptr_dst_minus -> B[0] (rsi)
    movq    %rbx, %rdi
    movq    %r12, %rsi

    # Vector loop: process 4 elements at a time
    # vec_count = M / 4
    # scalar_rem = M % 4
    movq    %r13, %r8
    movq    %r13, %r9
    shrq    $2, %r8                      # r8 = M / 4
    andq    $3, %r9                      # r9 = M % 4

    # Vector loop
    vcmpltd $0, %xmm1, %xmm1             # dummy to clear ymm1? No, let's just loop.
    # We'll use a simple decrement loop for the vector part.
    # If r8 == 0, skip.
    testq   %r8, %r8
    je      .L_phase1_scalar

.L_phase1_vec:
    # Load V0, V1, V2 from A
    vmovupd %ymm1, (%rdi)
    vmovupd %ymm2, 8(%rdi)
    vmovupd %ymm3, 16(%rdi)

    # Sum = V0 + V1 + V2
    vaddpd  %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1

    # Multiply by 1/3
    vmulpd  %ymm0, %ymm1

    # Store to B[1..4] (rsi points to B[0], so B[1] is at rsi+8)
    vmovupd %ymm1, 8(%rsi)

    # Advance pointers
    addq    $32, %rdi
    addq    $32, %rsi

    decq    %r8
    jne     .L_phase1_vec

    jmp     .L_phase1_after_vec

.L_phase1_scalar:
    # Scalar tail for Phase 1
    testq   %r9, %r9
    je      .L_phase1_after_vec

.L_phase1_scalar_loop:
    # Load A[i-1], A[i], A[i+1]
    # rdi points to A[i-1]
    # rsi points to B[i-1]
    movsd   0(%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   16(%rdi), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1

    # Store to B[i] (rsi+8)
    movsd   %xmm1, 8(%rsi)

    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r9
    jne     .L_phase1_scalar_loop

.L_phase1_after_vec:
    # --- Phase 2: Compute A from B ---
    # ptr_src_minus -> B[0] (rdi)
    # ptr_dst_minus -> A[0] (rsi)
    movq    %r12, %rdi
    movq    %rbx, %rsi

    # Vector loop: process 4 elements at a time
    movq    %r13, %r8
    movq    %r13, %r9
    shrq    $2, %r8                      # r8 = M / 4
    andq    $3, %r9                      # r9 = M % 4

    testq   %r8, %r8
    je      .L_phase2_scalar

.L_phase2_vec:
    # Load V0, V1, V2 from B
    vmovupd %ymm1, (%rdi)
    vmovupd %ymm2, 8(%rdi)
    vmovupd %ymm3, 16(%rdi)

    # Sum = V0 + V1 + V2
    vaddpd  %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1

    # Multiply by 1/3
    vmulpd  %ymm0, %ymm1

    # Store to A[1..4] (rsi points to A[0], so A[1] is at rsi+8)
    vmovupd %ymm1, 8(%rsi)

    # Advance pointers
    addq    $32, %rdi
    addq    $32, %rsi

    decq    %r8
    jne     .L_phase2_vec

    jmp     .L_phase2_after_vec

.L_phase2_scalar:
    # Scalar tail for Phase 2
    testq   %r9, %r9
    je      .L_phase2_after_vec

.L_phase2_scalar_loop:
    # Load B[i-1], B[i], B[i+1]
    # rdi points to B[i-1]
    # rsi points to A[i-1]
    movsd   0(%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   16(%rdi), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1

    # Store to A[i] (rsi+8)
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
