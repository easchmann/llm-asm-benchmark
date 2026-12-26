# nrm2: double nrm2(long n, const double *x)
# Computes the Euclidean norm: sqrt(sum(x[i]^2))
#
# Calling convention (System V AMD64):
#   rdi = n (long)
#   rsi = x (const double *)
#   Return value in xmm0
#
# Uses AVX for vectorized main loop, SSE/scalar for alignment and remainder.

    .file   "nrm2.S"
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # Save arguments
    mov     %rdi, %r13          # r13 = n (remaining element count)
    mov     %rsi, %r12          # r12 = x (current pointer)

    # Initialize accumulators
    # xmm1 = scalar accumulator (for alignment pre-pass and remainder post-pass)
    # ymm0 = vector accumulator (for AVX main loop)
    vpxor   %xmm1, %xmm1, %xmm1   # xmm1 = 0.0 (scalar acc)
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 (vector acc, all 4 lanes)

    # -------------------------------------------------------
    # Phase 1: Handle misalignment with scalar code
    # -------------------------------------------------------
    # Check if x is 32-byte aligned
    mov     %r12, %r14
    and     $31, %r14             # r14 = x & 31 (byte offset from 32-byte boundary)

    test    %r14, %r14
    je      .L_aligned            # If already aligned, skip alignment pre-pass

    # Not aligned: compute how many elements to process to reach alignment
    # bytes_needed = 32 - (x & 31)
    # elements_needed = bytes_needed / 8  (i.e., 1, 2, or 3)
    mov     $32, %r14
    sub     %r12, %r14            # r14 = 32 - (x & 31) ... wait, we need x & 31 again
    # Let me redo this more carefully
    mov     %r12, %r14
    and     $31, %r14             # r14 = x & 31
    mov     $32, %r15
    sub     %r14, %r15            # r15 = 32 - (x & 31) = bytes to alignment
    shr     $3, %r15              # r15 = elements to alignment (1, 2, or 3)

    # If n < r15, we can't align; just do all scalar
    cmp     %r15, %r13
    jb      .L_all_scalar         # if n < elements_to_align, go to scalar-only path

    # Process r15 elements scalar to align
.L_align_loop:
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %r12
    dec     %r15
    jnz     .L_align_loop

    # Now r12 is 32-byte aligned
.L_aligned:

    # -------------------------------------------------------
    # Phase 2: AVX main loop (process 4 doubles at a time)
    # -------------------------------------------------------
    # Only enter if n >= 4
    cmp     $4, %r13
    jb      .L_scalar_remainder   # if n < 4, skip to scalar remainder

    # r13 = number of elements remaining
    # Loop while r13 >= 4
.L_avx_loop:
    # Load 4 doubles (32 bytes) from r12
    vmovapd (%r12), %ymm1
    # Square each element
    vmulpd  %ymm1, %ymm1, %ymm1
    # Add to vector accumulator
    vaddpd  %ymm0, %ymm1, %ymm0
    # Advance pointer
    add     $32, %r12
    # Decrement count
    sub     $4, %r13
    # Check if we can continue
    cmp     $4, %r13
    jae     .L_avx_loop

    # -------------------------------------------------------
    # Phase 3: Scalar remainder (0 to 3 elements)
    # -------------------------------------------------------
.L_scalar_remainder:
    # r13 is now 0, 1, 2, or 3
    test    %r13, %r13
    je      .L_reduce             # if 0, skip to reduction

.L_scalar_loop:
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %r12
    dec     %r13
    jnz     .L_scalar_loop

    # -------------------------------------------------------
    # Phase 4: Reduce ymm0 to scalar and combine with xmm1
    # -------------------------------------------------------
.L_reduce:
    # Reduce ymm0 = [s0, s1, s2, s3] to a single scalar sum
    # Step 1: Extract high 128 bits of ymm0 into xmm1 temporarily? No, use another reg.
    # We'll use xmm3 for the high half.
    # vextractf128 xmm3, ymm0, 1   -> xmm3 = [s2, s3]
    # vaddpd xmm3, xmm0... wait, xmm0 is return reg, let's use a different approach.
    
    # Let's use:
    #   vextractf128 %xmm3, %ymm0, 1   # xmm3 = [s2, s3]
    #   Now xmm0 (low part of ymm0) = [s0, s1]
    #   But we need to be careful: the low 128 bits of ymm0 are in xmm0.
    
    # Actually, the low 128 bits of ymm0 are accessible as xmm0.
    # So: xmm0 = [s0, s1], xmm3 = [s2, s3]
    # haddpd xmm0, xmm3:
    #   Result: [s0+s1, s2+s3] in xmm0
    
    vextractf128 $1, %ymm0, %xmm3    # xmm3 = [s2, s3]
    vhaddpd  %xmm3, %xmm0, %xmm0     # xmm0 = [s0+s1, s2+s3]
    
    # Now reduce xmm0 = [a, b] to a single scalar
    # movhlps xmm3, xmm0  -> xmm3 = b (high 64 bits)
    # addsd xmm0, xmm3    -> xmm0 = a + b
    movhlps  %xmm0, %xmm3             # xmm3 = s2+s3 (high double)
    addsd    %xmm3, %xmm0             # xmm0 = (s0+s1) + (s2+s3) = sum of all 4
    
    # Combine with scalar accumulator xmm1
    addsd    %xmm0, %xmm1             # xmm1 = total sum of squares
    
    # Final: sqrt
    sqrtsd   %xmm1, %xmm0             # xmm0 = sqrt(total) = result
    
    # -------------------------------------------------------
    # Epilogue
    # -------------------------------------------------------
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    # -------------------------------------------------------
    # All-scalar path (when n < elements_to_align)
    # -------------------------------------------------------
.L_all_scalar:
    # r13 = n (elements to process), r12 = x
    # Process all n elements scalar
.L_all_scalar_loop:
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %r12
    dec     %r13
    jnz     .L_all_scalar_loop

    # ymm0 is still 0, so reduction will just add 0
    jmp     .L_reduce

    .size nrm2, .-nrm2
