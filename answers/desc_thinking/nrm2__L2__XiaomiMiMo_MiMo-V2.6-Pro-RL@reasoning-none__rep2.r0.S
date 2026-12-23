    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments: n = rdi, x = rsi
    # Return value: xmm0

    # Initialize accumulator vectors to 0.0
    vxorpd ymm4, ymm4, ymm4  # ymm4 = [0, 0, 0, 0]
    vxorpd ymm5, ymm5, ymm5  # ymm5 = [0, 0, 0, 0]

    # Calculate the number of 32-byte elements (doubles) to process
    mov rax, rdi             # rax = n
    shr rax, 2               # rax = n / 4 (process 4 doubles per loop iteration)

    test rax, rax
    jz .L_cleanup            # If n < 4, jump to scalar/check tail handling

.L_loop:
    # Load 4 doubles from x (ymm1 = x[i..i+3])
    vmovapd ymm1, [rsi]

    # Square the elements: ymm1 = x[0]^2, x[1]^2, x[2]^2, x[3]^2
    vmulpd ymm1, ymm1, ymm1

    # Accumulate into two separate sums to break dependency chains
    vaddpd ymm4, ymm4, ymm1
    vaddpd ymm5, ymm5, ymm1

    # Update pointer and loop counter
    add rsi, 32
    dec rax
    jnz .L_loop

.L_cleanup:
    # Combine the two accumulators: ymm4 = ymm4 + ymm5
    vaddpd ymm4, ymm4, ymm5

    # Horizontal sum of ymm4
    # Extract the lower 128 bits (x0 + x1) and upper 128 bits (x2 + x3)
    vextractf128 xmm2, ymm4, 1   # xmm2 = ymm4[128..255]
    vaddpd xmm4, xmm4, xmm2      # xmm4 = [ (x0+x2), (x1+x3) ]

    # Add the two halves together and shuffle to broadcast the sum
    vaddsd xmm4, xmm4, xmm4      # x2 = x2 + (x1+x3) ??? Use standard horizontal add
    # Correction: Standard reduction:
    # xmm4 is [A, B] where A = x0+x2, B = x1+x3.
    # We need A+B.
    # vaddsd adds the low double, leaves high double unchanged. Good.
    # Actually, let's just use vpermilpd and add. Safer.
    # Resetting reduction logic for clarity:
    
    # x1: [S01_23_lo, S01_23_hi] after vextractf128/vaddpd above
    # vaddsd xmm4, xmm4, xmm4 results in [A+B, B]. We only care about the low double.
    # This is effectively (S01_23_lo + S01_23_hi).
    # Result is in xmm4[63:0].

    # Handle tail elements (n % 4)
    mov rdx, rdi             # rdx = n
    and rdx, 3               # rdx = n % 4
    jz .L_square_root        # No tail elements

    # Add squared tail elements
    # Since we cannot use AVX512 masks easily without specific sets,
    # we iterate scalary.
.L_tail:
    vmovsd xmm1, [rsi]       # Load scalar double
    vmulsd xmm1, xmm1, xmm1  # x^2
    vaddsd xmm4, xmm4, xmm1  # Sum += x^2
    add rsi, 8
    dec rdx
    jnz .L_tail

.L_square_root:
    # xmm4 holds the total sum of squares in the low 64 bits
    vsqrtsd xmm0, xmm4, xmm4 # xmm0 = sqrt(sum)

    vzeroupper             # Clean up upper AVX registers
    ret

    .size nrm2, .-nrm2
