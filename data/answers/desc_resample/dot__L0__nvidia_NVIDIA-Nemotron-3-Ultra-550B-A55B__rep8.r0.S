.section .text
.global dot
.type dot, @function
dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # Return value in xmm0

    # Handle small n (<= 3) with scalar code
    cmp     $3, %rdi
    jbe     .L_scalar_entry

    # Main vector loop (AVX2, 4 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0       # Clear accumulator (ymm0)
    mov     %rdi, %rcx
    shr     $2, %rcx                  # rcx = n / 4
    test    %rcx, %rcx
    je      .L_horiz_sum              # Should not happen if n>=4, but safe

.L_vector_loop:
    vmovupd (%rsi), %ymm1             # Load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm2             # Load 4 doubles from y (unaligned)
    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0       # Accumulate
    add     $32, %rsi                 # Advance x pointer (4 * 8 bytes)
    add     $32, %rdx                 # Advance y pointer
    dec     %rcx
    jne     .L_vector_loop

.L_horiz_sum:
    # Horizontal sum of ymm0 (4 doubles) into xmm0
    # ymm0 = [d3, d2 | d1, d0] (high 128 | low 128)
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits (d3, d2)
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [d1+d3, d0+d2]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [(d0+d2)+(d1+d3), ...]
    # Result is in low qword of xmm0

    # Process remainder elements (n % 4)
    and     $3, %rdi
    je      .L_done

.L_scalar_loop:
    movsd   (%rsi), %xmm1             # Load x[i]
    movsd   (%rdx), %xmm2             # Load y[i]
    mulsd   %xmm2, %xmm1              # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0              # Accumulate scalar
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .L_scalar_loop

.L_done:
    vzeroupper                        # Clean upper YMM state for ABI compatibility
    ret

# Scalar entry point for n <= 3
.L_scalar_entry:
    vxorpd  %xmm0, %xmm0, %xmm0       # Clear accumulator
    test    %rdi, %rdi
    je      .L_done
    jmp     .L_scalar_loop

.size dot, .-dot
