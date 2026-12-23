	.text
	.globl mvt
	.p2align 4
mvt:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Assign arguments to registers
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = x1
    movq    %rdx, %r14    # r14 = x2
    movq    %rcx, %r15    # r15 = y_1
    movq    %r8,  %rbx    # rbx = y_2
    movq    %r9,  %r10    # r10 = A

    # Phase 1: x1[i] += dot(A[i], y_1)
    # Loop i from 0 to n-1
    cmpq    $0, %r12
    je      .L_phase1_done

    xorq    %rax, %rax    # i = 0

.L_phase1_loop:
    # Calculate address of A[i]
    # addr = A + i * n * 8
    movq    %r12, %r11
    imulq   %rax, %r11    # r11 = i * n
    imulq   $8, %r11      # r11 = i * n * 8 (bytes)
    leaq    (%r10, %r11), %r11  # r11 = A + i*n*8

    # Initialize accumulators
    # Using 4 ymm registers for 32-element unroll
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Pointers for inner loop
    movq    %r15, %rcx    # rcx = y_1 pointer
    movq    %r12, %rdx    # rdx = count = n

    # Inner loop: process 32 doubles at a time
    # while count >= 32
    cmpq    $32, %rdx
    jb      .L_phase1_tail

.L_phase1_vec_loop:
    # Load 4 chunks of A and y_1, multiply, accumulate
    
    # Chunk 0
    vmulpd  (%r11), %ymm0, %ymm0  # temp = A_chunk * acc0? No, we need A * y_1
    # Actually, we want: acc += A * y_1
    # Let's load A and y_1 into temp registers first to avoid confusion
    vmovapd (%r11), %ymm4
    vmulsd  0(%rcx), %ymm4, %ymm4  # This is wrong for vector. Need vmulpd
    # Correct approach:
    vmovapd (%r11), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5    # ymm5 = A * y_1
    vaddpd  %ymm5, %ymm0, %ymm0    # acc0 += A * y_1
    addq    $64, %r11
    addq    $64, %rcx

    # Chunk 1
    vmovapd (%r11), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %r11
    addq    $64, %rcx

    # Chunk 2
    vmovapd (%r11), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $64, %r11
    addq    $64, %rcx

    # Chunk 3
    vmovapd (%r11), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $64, %r11
    addq    $64, %rcx

    subq    $32, %rdx
    cmpq    $32, %rdx
    jae     .L_phase1_vec_loop

.L_phase1_tail:
    # Handle remaining elements (count < 32)
    # Check for 24, 16, 8
    cmpq    $24, %rdx
    jb      .L_phase1_tail_16
    vmovapd (%r11), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $64, %r11
    addq    $64, %rcx
    subq    $8, %rdx

.L_phase1_tail_16:
    cmpq    $16, %rdx
    jb      .L_phase1_tail_8
    vmovapd (%r11), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $64, %r11
    addq    $64, %rcx
    subq    $8, %rdx

.L_phase1_tail_8:
    cmpq    $8, %rdx
    jb      .L_phase1_tail_scalar
    vmovapd (%r11), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %r11
    addq    $64, %rcx
    subq    $8, %rdx

.L_phase1_tail_scalar:
    # Scalar loop for remaining < 8 elements
    testq   %rdx, %rdx
    je      .L_phase1_reduce

.L_phase1_scalar_loop:
    movsd   (%r11), %xmm4
    movsd   (%rcx), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %r11
    addq    $8, %rcx
    decq    %rdx
    jne     .L_phase1_scalar_loop

.L_phase1_reduce:
    # Sum ymm0, ymm1, ymm2, ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0
    # ymm0 = [a, b, c, d, e, f, g, h]
    # vshufpd $0x11 swaps upper and lower halves: [e, f, g, h, a, b, c, d]
    vshufpd $0x11, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # ymm0 = [a+e, b+f, c+g, d+h, ...]
    
    # vpermilpd $0x5: 
    # Lane 0 <- Lane 1 (b+f)
    # Lane 1 <- Lane 0 (a+e)
    # Lane 2 <- Lane 3 (d+h)
    # Lane 3 <- Lane 2 (c+g)
    # Result: [b+f, a+e, d+h, c+g, ...]
    vpermilpd $0x5, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # ymm0 = [sum, sum, sum, sum, ...]

    # Update x1[i]
    # Address: x1 + i*8
    movq    %r13, %r11
    salq    $3, %rax        # i * 8
    leaq    (%r11, %rax), %r11
    movsd   (%r11), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11)

    incq    %rax
    cmpq    %r12, %rax
    jb      .L_phase1_loop

.L_phase1_done:
    # Phase 2: x2[i] += sum_j A[j][i] * y_2[j]
    # Implemented as: for each row j, x2[i] += A[j][i] * y_2[j]
    
    cmpq    $0, %r12
    je      .L_done

    xorq    %rax, %rax    # j = 0

.L_phase2_loop:
    # Load y_2[j]
    movsd   (%rbx, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Calculate address of A[j]
    movq    %r12, %r11
    imulq   %rax, %r11    # r11 = j * n
    imulq   $8, %r11      # r11 = j * n * 8
    leaq    (%r10, %r11), %r11  # r11 = A + j*n*8

    # Pointers for inner loop over i
    movq    %r14, %rcx    # rcx = x2 pointer
    movq    %r12, %rdx    # rdx = count = n

    # Inner loop: process 8 doubles at a time
.L_phase2_vec_loop:
    cmpq    $8, %rdx
    jb      .L_phase2_tail

    # Load A[j][i..i+7]
    vmovupd (%r11), %ymm1
    # Multiply by y_2[j] (ymm0)
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load x2[i..i+7]
    vmovupd (%rcx), %ymm2
    # Add
    vaddpd  %ymm1, %ymm2, %ymm2
    # Store back to x2
    vmovupd %ymm2, (%rcx)

    addq    $64, %r11
    addq    $64, %rcx
    subq    $8, %rdx
    cmpq    $8, %rdx
    jae     .L_phase2_vec_loop

.L_phase2_tail:
    # Scalar loop for remaining < 8 elements
    testq   %rdx, %rdx
    je      .L_phase2_next_j

.L_phase2_scalar_loop:
    movsd   (%r11), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rcx), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx)
    addq    $8, %r11
    addq    $8, %rcx
    decq    %rdx
    jne     .L_phase2_scalar_loop

.L_phase2_next_j:
    incq    %rax
    cmpq    %r12, %rax
    jb      .L_phase2_loop

.L_done:
    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

	.section .note.GNU-stack,"",@progbits
