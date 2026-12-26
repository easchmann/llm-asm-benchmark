	.text
	.globl mvt
	.p2align 4

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Args (System V AMD64 ABI):
# %rdi = n
# %rsi = x1
# %rdx = x2
# %rcx = y_1
# %r8  = y_2
# %r9  = A

mvt:
    # Prologue: save callee-saved registers
    # 5 pushes = 40 bytes. To maintain 16-byte stack alignment:
    # Entry %rsp is 16-byte aligned (assuming caller compliance).
    # After 5 pushes, %rsp is 40 bytes lower. 40 % 16 = 8.
    # So %rsp is misaligned by 8 bytes.
    # We push another 8 bytes of padding (or sub $8) to align.
    # We will use sub $8, %rsp after pushes to keep it simple.
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Move arguments to dedicated registers
    # %r12 = n
    # %r13 = x1
    # %r14 = x2
    # %r15 = y_1
    # %rbx = y_2
    # %r10 = A (caller-saved, safe to use as temp pointer base)
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %r10

    # If n == 0, nothing to do (though spec says n >= 1)
    cmpq    $0, %r12
    je      .L_done

    # =================================================================
    # Phase 1: x1[i] += sum_j A[i][j] * y_1[j]
    # =================================================================
    xorq    %rax, %rax    # i = 0

.L_p1_outer:
    # Calculate pointer to A[i*n]
    movq    %r12, %r11
    imulq   %rax, %r11
    shlq    $3, %r11      # * 8
    leaq    (%r10, %r11), %r11  # %r11 = &A[i][0]

    # Pointers for inner loop
    movq    %r15, %rcx    # %rcx = y_1
    movq    %r11, %r8     # %r8 = &A[i][0]
    movq    %r12, %rdx    # %rdx = n (count)

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Vectorized main loop: unroll by 4 (32 elements)
    # Requires count >= 32
    cmpq    $32, %rdx
    jb      .L_p1_tail

.L_p1_vec:
    # Process 32 elements in 4 chunks of 8
    # Chunk 0
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vfmul132pd %ymm5, %ymm4, %ymm4  # or vmulpd %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 1
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vfmul132pd %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 2
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vfmul132pd %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 3
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vfmul132pd %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $64, %r8
    addq    $64, %rcx

    subq    $32, %rdx
    cmpq    $32, %rdx
    jae     .L_p1_vec

.L_p1_tail:
    # Handle remaining 1..31 elements
    # Check for 8-element blocks
    cmpq    $8, %rdx
    jb      .L_p1_scalar

.L_p1_vec_tail:
    # Process 8 elements
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vfmul132pd %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3  # Add to ymm3 for simplicity
    addq    $64, %r8
    addq    $64, %rcx
    subq    $8, %rdx
    cmpq    $8, %rdx
    jae     .L_p1_vec_tail

.L_p1_scalar:
    # Process remaining 1..7 elements
    testq   %rdx, %rdx
    je      .L_p1_reduce

.L_p1_scalar_loop:
    movsd   (%r8), %xmm4
    movsd   (%rcx), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0    # Accumulate in xmm0
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rdx
    jne     .L_p1_scalar_loop

.L_p1_reduce:
    # Reduce ymm0..ymm3 and xmm0
    # First, add scalar accumulator xmm0 to ymm0
    # ymm0 currently has 8 doubles. xmm0 has 1 double in lane 0.
    # We can just add xmm0 to the first lane of ymm0? No, easier to just add xmm0 to ymm0 (broadcasts? No, addsd adds lane 0).
    # Actually, `vaddsd` adds to lane 0.
    vaddsd  %xmm0, %ymm0, %ymm0

    # Sum ymm0 + ymm1 + ymm2 + ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0
    # ymm0 = [a0, a1, a2, a3, a4, a5, a6, a7]
    # Move upper 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0  # xmm0 = [a0+a4, a1+a5, a2+a6, a3+a7]

    # Reduce xmm0 (4 doubles) to scalar
    # xmm0 = [b0, b1, b2, b3] where b_i = a_i + a_{i+4}
    # Shuffle to get [b2, b3]
    vshufpd $0x33, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0  # xmm0 = [b0+b2, b1+b3]

    # Add the two halves
    # xmm0[0] += xmm0[1]
    # movhlps gets upper 64 bits to lower
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    # Update x1[i]
    # x1 is at %r13, index i is %rax
    movsd   (%r13, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13, %rax, 8)

    incq    %rax
    cmpq    %r12, %rax
    jb      .L_p1_outer

    # =================================================================
    # Phase 2: x2[i] += sum_j A[j][i] * y_2[j]
    # Implemented as: for each row j, x2[i] += A[j][i] * y_2[j]
    # =================================================================
    xorq    %rax, %rax    # j = 0

.L_p2_outer:
    # Load y_2[j]
    movsd   (%rbx, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # Broadcast to all 8 lanes

    # Calculate pointer to A[j*n]
    movq    %r12, %r11
    imulq   %rax, %r11
    shlq    $3, %r11
    leaq    (%r10, %r11), %r8  # %r8 = &A[j][0]

    # Pointers
    movq    %r14, %rcx    # %rcx = x2
    movq    %r12, %rdx    # %rdx = n

.L_p2_vec:
    cmpq    $8, %rdx
    jb      .L_p2_tail

    # Load A[j][i..i+7]
    vmovupd (%r8), %ymm1
    # Multiply by y_2[j]
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load x2[i..i+7]
    vmovupd (%rcx), %ymm2
    # Add
    vaddpd  %ymm1, %ymm2, %ymm2
    # Store back
    vmovupd %ymm2, (%rcx)

    addq    $64, %r8
    addq    $64, %rcx
    subq    $8, %rdx
    cmpq    $8, %rdx
    jae     .L_p2_vec

.L_p2_tail:
    testq   %rdx, %rdx
    je      .L_p2_next_j

.L_p2_scalar_loop:
    movsd   (%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rcx), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx)
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rdx
    jne     .L_p2_scalar_loop

.L_p2_next_j:
    incq    %rax
    cmpq    %r12, %rax
    jb      .L_p2_outer

.L_done:
    # Epilogue
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

	.section .note.GNU-stack,"",@progbits
