	.text
	.globl mvt
	.p2align 4

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Args:
# %rdi = n
# %rsi = x1
# %rdx = x2
# %rcx = y_1
# %r8  = y_2
# %r9  = A

mvt:
    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Ensure 16-byte alignment for AVX instructions if we were using aligned versions, 
    # but we use unaligned, so it's less critical. 
    # However, good practice. 
    # 5 pushes = 40 bytes. 40 % 16 = 8. 
    # So %rsp is misaligned by 8. 
    # sub $8, %rsp makes it 16-byte aligned relative to the *original* %rsp?
    # Original %rsp was 16-byte aligned (System V).
    # After 5 pushes, %rsp is 8-byte aligned (offset 40).
    # sub $8, %rsp -> offset 48, which is 0 mod 16. 
    # So %rsp is 16-byte aligned.
    subq    $8, %rsp

    # Save arguments to callee-saved or dedicated registers
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = x1
    movq    %rdx, %r14    # r14 = x2
    movq    %rcx, %r15    # r15 = y_1
    movq    %r8,  %rbx    # rbx = y_2
    movq    %r9,  %r10    # r10 = A

    # Check if n == 0
    cmpq    $0, %r12
    je      .L_done

    # Phase 1: Compute x1[i] += dot(A[i], y_1) for i in 0..n-1
    # Outer loop over i
    xorq    %rax, %rax    # i = 0

.L_phase1_outer:
    # Calculate pointer to A[i]
    # offset = i * n * 8
    movq    %r12, %r11
    imulq   %rax, %r11    # r11 = i * n
    imulq   $8, %r11      # r11 = i * n * 8
    leaq    (%r10, %r11), %r11  # r11 = ptr to A[i]

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Pointers for inner loop
    movq    %r15, %rcx    # rcx = ptr to y_1
    movq    %r12, %rdx    # rdx = count (n)
    movq    %r11, %r8     # r8 = ptr to A[i]

    # Vectorized inner loop (unrolled by 4 to process 32 doubles)
    # Condition: count >= 32
    cmpq    $32, %rdx
    jb      .L_phase1_tail

.L_phase1_vec:
    # Chunk 0
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 1
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 2
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 3
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $64, %r8
    addq    $64, %rcx

    subq    $32, %rdx
    cmpq    $32, %rdx
    jae     .L_phase1_vec

.L_phase1_tail:
    # Handle remaining 1-31 elements
    # Try to process 24, 16, 8, then scalar
    cmpq    $24, %rdx
    jb      .L_phase1_tail_16
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $64, %r8
    addq    $64, %rcx
    subq    $8, %rdx

.L_phase1_tail_16:
    cmpq    $16, %rdx
    jb      .L_phase1_tail_8
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $64, %r8
    addq    $64, %rcx
    subq    $8, %rdx

.L_phase1_tail_8:
    cmpq    $8, %rdx
    jb      .L_phase1_scalar_loop
    vmovupd (%r8), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %r8
    addq    $64, %rcx
    subq    $8, %rdx

.L_phase1_scalar_loop:
    testq   %rdx, %rdx
    je      .L_phase1_reduce
    movsd   (%r8), %xmm4
    movsd   (%rcx), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rdx
    jne     .L_phase1_scalar_loop

.L_phase1_reduce:
    # Sum ymm0..ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0
    # ymm0 contains 8 doubles: [a,b,c,d,e,f,g,h]
    # 1. Add upper half to lower half
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # xmm0 = [a+e, b+f, c+g, d+h]
    
    # 2. Reduce xmm0 (4 doubles) to scalar
    # Add [c+g, d+h] to [a+e, b+f]
    vshufpd $0x33, %xmm0, %xmm0, %xmm1  # xmm1 = [c+g, d+h, c+g, d+h]
    vaddpd  %xmm1, %xmm0, %xmm0         # xmm0 = [a+e+c+g, b+f+d+h, ...]
    
    # 3. Add the two resulting doubles
    # xmm0[0] and xmm0[1]
    movhlps %xmm0, %xmm1               # xmm1[0] = xmm0[1] (b+f+d+h)
    addsd   %xmm1, %xmm0               # xmm0[0] is total sum

    # Update x1[i]
    movsd   (%r13, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13, %rax, 8)

    incq    %rax
    cmpq    %r12, %rax
    jb      .L_phase1_outer

.L_phase1_done:
    # Phase 2: Compute x2[i] += sum_j A[j][i] * y_2[j]
    # Optimized as: for each row j, x2[i] += A[j][i] * y_2[j]
    # Outer loop over j (row index of A)
    xorq    %rax, %rax    # j = 0

.L_phase2_outer:
    # Load y_2[j]
    movsd   (%rbx, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = y_2[j]

    # Calculate pointer to A[j]
    movq    %r12, %r11
    imulq   %rax, %r11
    imulq   $8, %r11
    leaq    (%r10, %r11), %r8  # r8 = ptr to A[j]

    # Inner loop over i (columns)
    # x2 is in r14. We update x2[i] for all i.
    movq    %r14, %rcx    # rcx = ptr to x2
    movq    %r12, %rdx    # rdx = count (n)

.L_phase2_vec:
    cmpq    $8, %rdx
    jb      .L_phase2_tail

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
    jae     .L_phase2_vec

.L_phase2_tail:
    testq   %rdx, %rdx
    je      .L_phase2_next_j
    movsd   (%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rcx), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx)
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rdx
    jne     .L_phase2_tail

.L_phase2_next_j:
    incq    %rax
    cmpq    %r12, %rax
    jb      .L_phase2_outer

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
