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
    subq    $8, %rsp

    # Save arguments to callee-saved or dedicated registers
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = x1
    movq    %rdx, %r14    # r14 = x2
    movq    %rcx, %r15    # r15 = y_1
    movq    %r8,  %rbx    # rbx = y_2
    movq    %r9,  %r10    # r10 = A (caller-saved, okay to use in function body if we don't clobber args we need later? Wait, r10 is caller saved. We can use it. But we saved all args to r12-r15, rbx. A is the only one left. Let's use r10 for A.)

    # Check if n == 0 (problem says n >= 1, but good practice)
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
    movq    %r11, %r8     # r8 = ptr to A[i] (using r8 as temp pointer since it's caller saved and we're done with y_2 ptr in rbx)

    # Vectorized inner loop (unrolled by 4 to process 32 doubles)
    # Condition: count >= 32
    cmpq    $32, %rdx
    jb      .L_phase1_tail

.L_phase1_vec:
    # Chunk 0
    vmovapd (%r8), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 1
    vmovapd (%r8), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 2
    vmovapd (%r8), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $64, %r8
    addq    $64, %rcx

    # Chunk 3
    vmovapd (%r8), %ymm4
    vmovapd (%rcx), %ymm5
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
    vmovapd (%r8), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $64, %r8
    addq    $64, %rcx
    subq    $8, %rdx

.L_phase1_tail_16:
    cmpq    $16, %rdx
    jb      .L_phase1_tail_8
    vmovapd (%r8), %ymm4
    vmovapd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $64, %r8
    addq    $64, %rcx
    subq    $8, %rdx

.L_phase1_tail_8:
    cmpq    $8, %rdx
    jb      .L_phase1_scalar_loop
    vmovapd (%r8), %ymm4
    vmovapd (%rcx), %ymm5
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
    # ymm0 contains 8 doubles.
    # vpermilpd $0x11 swaps upper and lower 128-bit parts.
    # Actually, let's use the standard reduction technique for 256-bit.
    # Step 1: Add upper half to lower half.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0 has sum of [0-3] + sum of [4-7] element-wise.
    # xmm0 = [a+e, b+f, c+g, d+h]
    
    # Step 2: Reduce xmm0 to scalar.
    # Use vshufpd $0x11 to swap top and bottom 64-bit lanes? No.
    # Let's use the 128-bit reduction.
    # xmm0 = [s0, s1, s2, s3]
    # We want s0+s1+s2+s3.
    # Add xmm0 to itself with shift?
    # vaddpd $0x01? No.
    # Let's just do it manually or with shuffles.
    # Move s2 to s0? No.
    # Let's add s2 and s3 to s0 and s1.
    # This is tricky without AVX2 blend.
    # Simple way:
    # Add s2 to s0, s3 to s1.
    # This requires shuffles.
    # Alternative:
    # vshufpd $0x88, xmm0, xmm0, xmm1 -> [s0, s0, s2, s2]
    # vaddpd xmm1, xmm0, xmm0 -> [s0+s0? No.
    
    # Let's use a simpler, slightly slower but correct method for 128-bit reduction.
    # xmm0 = [a, b, c, d]
    # vshufpd $0x33, xmm0, xmm0, xmm1 -> [c, d, c, d]
    # vaddpd xmm1, xmm0, xmm0 -> [a+c, b+d, c+c, d+d]
    # Now we need (a+c) + (b+d).
    # vshufpd $0x44, xmm0, xmm0, xmm1 -> [b+d, b+d, d+d, d+d]? No.
    # vextractf128 not available for xmm.
    # Let's use permil.
    # vpermilpd $0x01, xmm0, xmm0, xmm1 -> [b, a, d, c]
    # vaddpd xmm1, xmm0, xmm0 -> [a+b, b+a, c+d, d+c]
    # Now we need (a+b) + (c+d).
    # This is getting complicated. Let's just add scalars from the final vector.
    # Or use the fact that we only need one double.
    
    # Let's restart the horizontal sum for ymm0 correctly.
    # ymm0 = [a,b,c,d,e,f,g,h]
    # vaddpd %ymm1, %ymm0, %ymm0 was done earlier? No, that was summing accumulators.
    # We have ymm0 = sum of all elements.
    
    # Correct horizontal sum for ymm:
    # 1. Add upper 128-bit to lower 128-bit.
    #    vextractf128 $1, %ymm0, %xmm1
    #    vaddpd %xmm1, %xmm0, %xmm0
    #    Now xmm0 = [a+e, b+f, c+g, d+h]
    # 2. Reduce xmm0.
    #    # Add lower and upper 64-bit parts of the 128-bit vector.
    #    # We can use vshufpd to move c+g and d+h to positions 0 and 1.
    #    vshufpd $0x88, %xmm0, %xmm0, %xmm1  # xmm1 = [a+e, a+e, c+g, c+g]
    #    vaddpd %xmm1, %xmm0, %xmm0          # xmm0 = [2(a+e), 2(b+f)? No.
    #    # This doesn't work directly because shufpd replicates pairs.
    
    # Let's use this standard sequence:
    # vshufpd $0x11, %xmm0, %xmm0, %xmm1  # Swap upper and lower 64-bit halves
    #                                      # xmm1 = [c+g, d+h, a+e, b+f]
    # vaddpd %xmm1, %xmm0, %xmm0          # xmm0 = [a+e+c+g, b+f+d+h, ...]
    # Now xmm0[0] is the total sum.
    
    # Let's apply this:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # xmm0 = [a+e, b+f, c+g, d+h]
    vshufpd $0x11, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # xmm0[0] is the final sum.

    # Update x1[i]
    # x1 is in r13. Index is rax.
    # Address = r13 + rax*8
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
