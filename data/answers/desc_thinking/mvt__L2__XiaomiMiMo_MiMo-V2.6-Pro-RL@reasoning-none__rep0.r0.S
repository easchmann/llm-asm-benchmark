    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1 (base)
    movq    %r8,  %rbx      # rbx = y_2 (base)

    # Check n == 0
    testq   %r12, %r12
    jz      .L_done

    # Calculate row stride in bytes: n * 8
    leaq    (%r12, %r12, 8), %r8    # This calculates n*9. Wait.
    # Correct: n * 8
    movq    %r12, %r8
    shlq    $3, %r8             # r8 = row_stride (bytes)

    # ---------------------------------------------------------
    # x1 = x1 + A * y_1
    # ---------------------------------------------------------
    xorq    %rcx, %rcx          # i = 0

.L_loop1:
    cmpq    %r12, %rcx
    jae     .L_start_x2

    # Compute row start address: A + i * n * 8
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    leaq    (%r9, %rdx, 8), %rdx    # rdx = &A[i, 0]

    # Reset working pointers
    movq    %r15, %rsi          # rsi = y_1 (working)
    
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2 # For scalar remainder

    movq    %r12, %rdi          # rdi = n (counter)

.L_vec1:
    cmpq    $8, %rdi
    jb      .L_scalar1

    vmovupd (%rsi), %ymm3
    vmovupd 32(%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmovupd 32(%rdx), %ymm6

    vfmadd231pd %ymm3, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .L_vec1

.L_scalar1:
    testq   %rdi, %rdi
    jz      .L_accum1

.L_s_loop1:
    vmovsd  (%rdx), %xmm7
    vfmadd231sd (%rsi), %xmm7, %xmm2
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rdi
    jnz     .L_s_loop1

.L_accum1:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0

    # Add to x1[i]
    vaddsd  (%r13, %rcx, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rcx, 8)

    incq    %rcx
    jmp     .L_loop1

.L_start_x2:
    # ---------------------------------------------------------
    # x2 = x2 + A^T * y_2
    # ---------------------------------------------------------
    xorq    %rcx, %rcx          # j = 0

.L_loop2:
    cmpq    %r12, %rcx
    jae     .L_done

    # Compute column start address: A + j * 8
    leaq    (%r9, %rcx, 8), %rdx    # rdx = &A[0, j]

    # Working pointer for y_2
    movq    %rbx, %rsi          # rsi = y_2
    
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    movq    %r12, %rdi          # rdi = n

    # For the second loop, A is strided, y_2 is contiguous.
    # We can't efficiently vectorize A loads without gather, but we can
    # vectorize the multiply if we unroll and use broadcasts.
    # However, gather is usually faster or just scalar.
    # Let's use a hybrid: load a block of y_2, broadcast-load A elements, multiply.
    
    movq    %rdi, %r10          # limit
    andq    $-8, %rdi           # Process in chunks of 8
    testq   %rdi, %rdi
    jz      .L_scalar2_prep

.L_vec2:
    # Load 8A contiguous from y_2
    vmovupd (%rsi), %ymm3       # y_2[j..j+3]
    vmovupd 32(%rsi), %ymm4     # y_2[j+4..j+7]

    # Load and broadcast 8A elements from A column
    # addr: 0, r8, 2*r8 ...
    vfmadd231pd 0(%rdx), %ymm3, %ymm0  # Cannot do broadcast here
    # FMA without broadcast requires matching shapes.
    # We must broadcast A elements to YMM.
    
    # Load A[0, j]
    vbroadcastsd 0(%rdx), %ymm5
    vbroadcastsd (%rdx, %r8, 1), %ymm6
    
    # This is getting too chunky.
    # Let's stick to the simple scalar loop for x2, possibly unrolled.
    # Given the constraints "Complete .S file", correctness > micro-optimization
    # for the strided case.
    
    jmp     .L_scalar2_unrolled

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.L_scalar2_prep:
    movq    %r10, %rdi

.L_scalar2_unrolled:
    # Simple unrolled loop for strided access
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator

.L_s_loop2:
    testq   %rdi, %rdi
    jz      .L_accum2

    # 1
    vmovsd  (%rdx), %xmm2
    vfmadd231sd (%rsi), %xmm2, %xmm0
    addq    %r8, %rdx
    addq    $8, %rsi
    decq    %rdi
    jnz     .L_s_loop2

.L_accum2:
    vaddsd  (%r14, %rcx, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rcx, 8)

    incq    %rcx
    jmp     .L_loop2

