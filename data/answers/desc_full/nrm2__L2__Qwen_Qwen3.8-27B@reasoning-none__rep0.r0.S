# x86-64 assembly implementation of nrm2
# double nrm2(long n, const double *x)
# System V calling convention:
#   %rdi = n (long, number of elements)
#   %rsi = x (const double *)
# Returns: %xmm0 = sqrt(sum(x[i]^2))

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Prologue: we need to preserve some registers
    # We'll use:
    #   %rdx - loop counter / remaining count
    #   %rax - pointer to x
    #   %xmm0 - accumulator (result)
    #   %xmm1 - temporary for one element
    #   %xmm2, %xmm3, %xmm4 - vector temporaries for AVX2 (8 doubles at a time)
    #
    # Strategy: Use AVX2 to process 8 doubles at a time.
    # For each group of 8:
    #   - load 8 doubles
    #   - square each (vmulpd)
    #   - accumulate into a vector accumulator
    # After processing all full groups of 8, handle remaining 0-7 elements
    # Then sum the vector accumulator components, then sqrt

    # Save callee-saved registers we'll use
    # We don't actually need to save any callee-saved registers if we're careful,
    # but let's think: we use %rdx, %rax as temporaries (caller-saved), 
    # and XMM registers. In System V, %xmm0-%xmm15 are all caller-saved.
    # So no need to save anything!
    # But wait - the return value is in %xmm0, and the caller expects %rdx to be preserved?
    # Actually, in System V, %rdx is a caller-saved register (it's also used for 3rd arg).
    # We just need to make sure our clobbers are fine.

    # Move arguments to working registers
    mov     %rdi, %rdx        # %rdx = n
    mov     %rsi, %rax        # %rax = x pointer

    # Check if n is small (less than 8), handle with scalar
    cmp     $8, %rdx
    jb      .Lscalar_loop     # if n < 8, jump to scalar loop

    # Vectorized loop: process 8 doubles at a time
    # Initialize vector accumulator to zero
    vpxor   %xmm0, %xmm0, %xmm0    # zero out %xmm0
    vmovdqa %ymm0, %ymm0           # also zero ymm0 (upper 128 bits)

.Lvector_loop:
    # Load 8 doubles from x
    vmovupd %ymm0, (%rax)         # load 8 doubles into ymm0
    # Square them
    vmulpd  %ymm0, %ymm0, %ymm1  # ymm1 = ymm0 * ymm0
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0  # ymm0 += ymm1

    # Advance pointer
    add     $64, %rax             # 8 doubles * 8 bytes = 64 bytes
    sub     $8, %rdx              # decrement count by 8

    # Check if we have at least 8 more elements
    cmp     $8, %rdx
    jae     .Lvector_loop         # if remaining >= 8, loop again

    # Now we have remaining elements (0 to 7) to handle
    # Sum the vector accumulator: ymm0 has 8 components
    # We need to sum all 8 components

    # Horizontal sum of 8 doubles in ymm0
    # First, sum upper 4 and lower 4
    # Move upper half to xmm1
    vmovhihp %ymm0, %xmm1        # xmm1 = upper 4 doubles of ymm0
    vmovlpd  %ymm0, %xmm2        # xmm2 = lower 4 doubles of ymm0
    vaddpd   %xmm1, %xmm2, %xmm2 # xmm2 = lower 4 + upper 4 (element-wise, gives 4 partial sums)
    
    # Now xmm2 has 4 values, each is sum of 2 original elements
    # Sum those 4: 
    # Move upper 2 to xmm3
    vmovhpd  %xmm2, %xmm3        # xmm3 = upper 2 doubles of xmm2
    vaddpd   %xmm3, %xmm2, %xmm2 # xmm2 += xmm3 (element-wise, gives 2 partial sums)
    
    # Now xmm2 has 2 values, each is sum of 4 original elements
    # Sum those 2:
    # Swap low and high and add
    vshufpd $1, %xmm2, %xmm2, %xmm3  # xmm3 = [high, low] of xmm2
    vaddpd   %xmm3, %xmm2, %xmm2     # xmm2 += xmm3, now both elements have the total sum

    # The total sum is in xmm2 (both elements now have the full sum)
    vmovlpd  %xmm2, %xmm0        # move to xmm0 for the scalar part

    # Check if there are remaining elements
    test    %rdx, %rdx
    je      .Ldone_vector         # if no remaining elements, skip to sqrt

.Lscalar_remaining:
    # Process remaining elements one by one (0 to 7 left)
    # x pointer is at rax, remaining count in rdx
.Lscalar_inner:
    vmovsd  (%rax), %xmm1        # load one double
    vcomisd %xmm1, %xmm1         # not needed, just multiply
    vmulsd  %xmm1, %xmm1, %xmm1  # square it
    addsd   %xmm1, %xmm0, %xmm0  # accumulate
    add     $8, %rax
    dec     %rdx
    jnz     .Lscalar_inner

.Ldone_vector:
    # Now sqrt the result
    vsqrtsd %xmm0, %xmm0, %xmm0
    # Return in xmm0
    
    # Epilogue: we don't need to restore anything
    ret

.Lscalar_loop:
    # Handle case where n < 8 entirely with scalar
    # n is in %rdx, x pointer in %rax
    # Initialize accumulator to zero
    vpxor   %xmm0, %xmm0, %xmm0

    test    %rdx, %rdx
    je      .Ldone_scalar         # if n == 0 (shouldn't happen per spec, but safe)

.Lscalar_loop_body:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    addsd   %xmm1, %xmm0, %xmm0
    add     $8, %rax
    dec     %rdx
    jnz     .Lscalar_loop_body

.Ldone_scalar:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
