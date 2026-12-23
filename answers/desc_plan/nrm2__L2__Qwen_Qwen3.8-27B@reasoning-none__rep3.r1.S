    .file   "nrm2.S"
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # Prologue
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # Save arguments
    mov     %rdi, %r13          # r13 = n (remaining element count)
    mov     %rsi, %r12          # r12 = x (current pointer)

    # Initialize scalar accumulator
    # We will use the low 64 bits of ymm0 as the main scalar accumulator for simplicity
    # and also accumulate vector sums into the other lanes, then reduce at the end.
    # Actually, a cleaner approach:
    # Use ymm0 for vector accumulation in the main loop.
    # Use a separate scalar double for the scalar parts.
    # Let's use xmm0 as the final return register and also as our scalar accumulator for
    # the non-vector parts (alignment and remainder).
    # We will reduce the vector part (ymm0) into xmm0 at the end.

    vpxor   %xmm0, %xmm0, %xmm0   # xmm0 = 0.0 (scalar accumulator for pre/post passes)
    vpxor   %ymm1, %ymm1, %ymm1   # ymm1 = 0.0 (vector accumulator for main AVX loop)

    # -------------------------------------------------------
    # Phase 1: Handle misalignment with scalar code
    # -------------------------------------------------------
    # Check if x is 32-byte aligned
    mov     %r12, %r14
    and     $31, %r14             # r14 = x & 31 (byte offset from 32-byte boundary)

    test    %r14, %r14
    je      .L_aligned            # If already aligned, skip alignment pre-pass

    # Not aligned: compute how many elements to process to reach alignment
    # We want to process k elements such that (r12 + k*8) % 32 == 0
    # (x & 31) is the current offset. We need (offset + k*8) % 32 == 0.
    # Since offset is 8, 16, or 24 (multiples of 8, non-zero, < 32):
    #   if offset == 8:  need k=3 (8+24=32)
    #   if offset == 16: need k=2 (16+16=32)
    #   if offset == 24: need k=1 (24+8=32)
    # k = (32 - offset) / 8
    mov     $32, %r15
    sub     %r14, %r15            # r15 = 32 - offset
    shr     $3, %r15              # r15 = (32 - offset) / 8 = k (1, 2, or 3)

    # If n < r15, we can't align; just do all scalar
    cmp     %r15, %r13
    jb      .L_all_scalar         # if n < elements_to_align, go to scalar-only path

    # Process r15 elements scalar to align
.L_align_loop:
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0          # Accumulate into xmm0 (scalar acc)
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

    # Loop while r13 >= 4
.L_avx_loop:
    # Load 4 doubles (32 bytes) from r12
    vmovapd (%r12), %ymm2
    # Square each element
    vmulpd  %ymm2, %ymm2, %ymm2
    # Add to vector accumulator
    vaddpd  %ymm1, %ymm2, %ymm1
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
    addsd   %xmm2, %xmm0          # Accumulate into xmm0 (scalar acc)
    add     $8, %r12
    dec     %r13
    jnz     .L_scalar_loop

    # -------------------------------------------------------
    # Phase 4: Reduce ymm1 to scalar and combine with xmm0
    # -------------------------------------------------------
.L_reduce:
    # ymm1 contains [s0, s1, s2, s3] which are the sums of squares for the vectorized parts.
    # We need to sum these 4 values and add them to xmm0 (which has the scalar pre/post parts).
    
    # Reduce ymm1 to a single double.
    # Extract high 128 bits
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [s2, s3]
    # Now xmm1 (low 128 bits of ymm1) is [s0, s1]
    # Use haddpd to sum pairs
    vhaddpd  %xmm2, %xmm1, %xmm1    # xmm1 = [s0+s1, s2+s3]
    
    # Now reduce xmm1 = [a, b] to a single scalar
    # movhlps xmm2, xmm1 -> xmm2 = b
    # addsd xmm1, xmm2   -> xmm1 = a + b
    movhlps  %xmm1, %xmm2           # xmm2 = s2+s3 (high double)
    addsd    %xmm2, %xmm1           # xmm1 = (s0+s1) + (s2+s3) = sum of all 4 vector lanes

    # Combine with scalar accumulator xmm0
    addsd    %xmm1, %xmm0           # xmm0 = total sum of squares

    # Final: sqrt
    sqrtsd   %xmm0, %xmm0           # xmm0 = sqrt(total) = result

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
    addsd   %xmm2, %xmm0          # Accumulate into xmm0 (scalar acc)
    add     $8, %r12
    dec     %r13
    jnz     .L_all_scalar_loop

    # ymm1 is still 0, so reduction will just add 0
    jmp     .L_reduce

    .size nrm2, .-nrm2
