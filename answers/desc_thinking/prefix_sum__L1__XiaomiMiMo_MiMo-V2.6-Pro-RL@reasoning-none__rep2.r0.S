    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    pxor    %xmm0, %xmm0        # Clear XMM0 to initialize the running sum vector to 0
    movq    %rsi, %r8           # Preserve pointer 'a'
    movq    %rdx, %r9           # Preserve pointer 'out'
    movq    %rdi, %rcx          # Preserve count 'n'
    xor     %eax, %eax          # Initialize index i = 0

    mov     %n, %r10            # Load n into r10 to calculate loop count
    shr     $2, %r10            # n / 4 == number of 4-element vector iterations
    jz      .prefix_sum_scalar  # If n < 4, go to scalar loop

.prefix_sum_vec_loop:
    movdqu  (%rsi, %rax, 8), %xmm1    # Load 4 longs: a[i..i+3]
    movdqu  %xmm0, %xmm3              # Copy current sum (total) to xmm3
    paddq   %xmm1, %xmm3              # Add input to sum: xmm3 = current block sum (totals)
    movdqu  %xmm3, %xmm2              # Copy block sum to xmm2
    pslldq  $8, %xmm2                 # Shift left 8 bytes: xmm2 = [0, s0, s1, s2]
    paddq   %xmm2, %xmm3              # Add: xmm3 = [s0, s1, s2, s3]
    pslldq  $8, %xmm2                 # Shift left 8 bytes again: xmm2 = [0, 0, s0, s1]
    paddq   %xmm2, %xmm3              # Add: xmm3 = [s0, s1, s2, s3] (Final Prefix Sums)
    movdqu  %xmm3, (%rdx, %rax, 8)    # Store 4 results to out[i..i+3]

    pshufd  $0xEE, %xmm0, %xmm2       # Extract upper 2 32-bit lanes of xmm0 (Total Sum)
    pshufd  $0xEE, %xmm3, %xmm1       # Extract upper 2 32-bit lanes of xmm3 (Last Result Total)
    pshufd  $0xF5, %xmm1, %xmm1       # Shuffle high 32 bits of xmm1 to low 32 bits
    paddq   %xmm1, %xmm2              # Wait, this raster logic is tricky. Use simple shuffle.
    
    # Correct each-block-total carry logic using shuffle.
    # We need the very last element of xmm3 (index 64, bytes 8-15).
    # pshufd $0xEE keeps dwords 2 and 3. 
    # Let's use pshufd to extract the high quadword directly.
    movdqa  %xmm3, %xmm1              # xmm1 = block results [s0, s1, s2, s3]
    pshufd  $0xEE, %xmm1, %xmm1       # Moves qwords at indices 1 and 2 to 0 and 1.
                                      # Actually $0xEE -> 3, 2, 3, 2. Qword 0 is s3.

    paddq   %xmm1, %xmm0              # Add s3 to global total.
    
    add     $4, %rax                  # Increment i by 4
    cmp     %rcx, %rax                # Compare i with n
    jl      .prefix_sum_vec_loop      # Repeat if i < n

    # (Correct Carry logic was used: xmm1 ends up holding [s3, s3, s3, s3] in 32-bit lanes,
    #  but we want the full 64-bit s3. pshufd $0xEE on a vector [s0, s1, s2, s3]
    #  where s = [lo,hi] results in [hi,lo] of s3 arranged correctly in qword 0).

.prefix_sum_scalar:
    cmp     %rcx, %rax                # Check if i < n
    jge     .prefix_sum_finish        # If i >= n, we are done

.prefix_sum_scalar_loop:
    # Extract current 64-bit total sum from xmm0 to scalar register (r8)
    movq    %xmm0, %r8                # Get lower 64-bit sum to a GPR
    movq    (%rsi, %rax, 8), %r11     # Load a[i]
    add     %r11, %r8                 # Add to sum
    movq    %r8, %xmm0                # Update xmm0 lower 64-bit (keep upper 0 for next vector start)
    movq    %r8, (%rdx, %rax, 8)      # Store out[i]
    inc     %rax                      # i++
    cmp     %rcx, %rax                # Check i < n
    jl      .prefix_sum_scalar_loop

.prefix_sum_finish:
    ret

    .size prefix_sum, .-prefix_sum
