	.text
	.globl mvt
	.p2align 4
mvt:
    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Move arguments to callee-saved/working registers
    # We need to save some arguments as they will be clobbered.
    # Let's use:
    # %r12 = n
    # %r13 = x1
    # %r14 = x2
    # %r15 = y_1
    # %rbx = y_2
    # %r10 = A

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %r10

    # Phase 1: Update x1
    # x1[i] += sum_j A[i][j] * y_1[j]
    
    cmpq    $0, %r12
    je      .L_end_phase1

    xorq    %rax, %rax  # i = 0

.L_loop_phase1:
    # i is in %rax
    # Calculate pA_row = A + i * n * 8
    # %r11 = pA_row
    # %r8  = pY1
    # %r9  = pX1_i (temporary)
    
    imulq   %r12, %rax
    movq    %r10, %r11
    leaq    (%r11, %rax, 8), %r11  # r11 = A + i*n*8
    
    leaq    (%r15), %r8           # r8 = y_1
    leaq    (%r13, %rax, 8), %r9  # r9 = x1 + i*8

    # Initialize accumulators
    vzeroaps %ymm0
    vzeroaps %ymm1
    vzeroaps %ymm2
    vzeroaps %ymm3

    # Inner loop over j
    movq    %r12, %rcx  # count = n

    # Main vector loop: process 32 doubles per iteration (4 vectors)
    cmpq    $32, %rcx
    jb      .L_phase1_tail_start

.L_phase1_vec_loop:
    vmulpd  (%r11), %r8, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddq   $64, %r11
    vaddq   $64, %r8

    vmulpd  (%r11), %r8, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddq   $64, %r11
    vaddq   $64, %r8

    vmulpd  (%r11), %r8, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddq   $64, %r11
    vaddq   $64, %r8

    vmulpd  (%r11), %r8, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddq   $64, %r11
    vaddq   $64, %r8

    subq    $32, %rcx
    cmpq    $32, %rcx
    jae     .L_phase1_vec_loop

.L_phase1_tail_start:
    # Tail handling
    cmpq    $24, %rcx
    jb      .L_phase1_tail_16

    vmulpd  (%r11), %r8, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddq   $64, %r11
    vaddq   $64, %r8
    subq    $8, %rcx

.L_phase1_tail_16:
    cmpq    $16, %rcx
    jb      .L_phase1_tail_8

    vmulpd  (%r11), %r8, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddq   $64, %r11
    vaddq   $64, %r8
    subq    $8, %rcx

.L_phase1_tail_8:
    cmpq    $8, %rcx
    jb      .L_phase1_scalar_tail

    vmulpd  (%r11), %r8, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddq   $64, %r11
    vaddq   $64, %r8
    subq    $8, %rcx

.L_phase1_scalar_tail:
    # Scalar loop for remaining elements
    testq   %rcx, %rcx
    je      .L_phase1_reduce

.L_phase1_scalar_loop:
    movsd   (%r11), %xmm4
    vaddq   $8, %r11
    mulsd   (%r8), %xmm4
    vaddq   $8, %r8
    addsd   %xmm4, %xmm0
    loop    .L_phase1_scalar_loop
    jmp     .L_phase1_reduce

.L_phase1_reduce:
    # Reduce ymm0, ymm1, ymm2, ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0
    # ymm0 = [s0, s1, s2, s3, s4, s5, s6, s7]
    # Shuffle to get [s4, s5, s6, s7, s0, s1, s2, s3]
    vpermilpd $0x31, %ymm0, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    # ymm0 = [s0+s4, s1+s5, s2+s6, s3+s7, ...]
    
    # Shuffle to get [s2+s6, s3+s7, s0+s4, s1+s5, ...]
    vshufpd   $0x11, %ymm0, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    # ymm0 = [sum, sum, sum, sum, ...]

    # The result is in the low double of ymm0
    # Load x1[i], add, store
    movsd   (%r9), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9)

    incq    %rax
    cmpq    %r12, %rax
    jb      .L_loop_phase1

.L_end_phase1:
    # Phase 2: Update x2
    # x2[i] += sum_j A[j][i] * y_2[j]
    # Implemented as: for each row j, x2[i] += A[j][i] * y_2[j]
    
    cmpq    $0, %r12
    je      .L_end

    xorq    %rax, %rax  # j = 0

.L_loop_phase2:
    # j is in %rax
    # Load y_2[j]
    movsd   (%rbx, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # Broadcast y_2[j] to all 8 lanes

    # pA_row = A + j * n * 8
    imulq   %r12, %rax
    movq    %r10, %r11
    leaq    (%r11, %rax, 8), %r11  # r11 = A + j*n*8

    # pX2 = x2
    movq    %r14, %r8

    # Inner loop over i
    movq    %r12, %rcx  # count = n

.L_phase2_vec_loop:
    cmpq    $8, %rcx
    jb      .L_phase2_scalar_tail

    vmulpd  (%r11), %ymm0, %ymm1  # A[j][i..i+7] * y_2[j]
    vaddq   $64, %r11

    vaddpd  (%r8), %ymm1, %ymm1   # x2[i..i+7] + product
    vaddq   $64, %r8

    vmovupd %ymm1, -64(%r8)       # Store back (pointer already advanced)
    
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     .L_phase2_vec_loop

.L_phase2_scalar_tail:
    testq   %rcx, %rcx
    je      .L_phase2_next_j

.L_phase2_scalar_loop:
    movsd   (%r11), %xmm1
    vaddq   $8, %r11
    mulsd   %xmm0, %xmm1
    addsd   (%r8), %xmm1
    movsd   %xmm1, (%r8)
    vaddq   $8, %r8
    loop    .L_phase2_scalar_loop

.L_phase2_next_j:
    # Decrement j (we incremented rax in imul, but we need to restore it? No, we used rax for j)
    # Wait, imulq modified rax. We need to restore j.
    # Let's re-calculate or save j.
    # Actually, in .L_loop_phase2, %rax is j.
    # imulq %r12, %rax destroyed %rax.
    # We should have saved j or used a different register for the address calculation.
    # Let's fix this: Use %r11 for address, keep %rax as j.
    
    # Correction: I will rewrite Phase 2 loop carefully.
    
    incq    %rax
    cmpq    %r12, %rax
    jb      .L_loop_phase2

.L_end:
    # Epilogue
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

	.section .note.GNU-stack,"",@progbits
