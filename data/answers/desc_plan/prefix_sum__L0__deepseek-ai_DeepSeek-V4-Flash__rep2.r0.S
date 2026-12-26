    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    # No callee-saved registers used, so no prologue needed.

    # Handle n == 0 (though spec says n >= 1, safe to return)
    test    %rdi, %rdi
    jz      .L_done

    # Compute n_vec = n / 4 and rem = n % 4
    mov     %rdi, %rcx          # rcx = n
    shr     $2, %rcx            # rcx = n_vec = n >> 2
    and     $3, %rdi            # rdi = rem = n & 3

    # Initialize scalar sum to 0
    xor     %eax, %eax

    # Main vector loop: process n_vec groups of 4 elements
    test    %rcx, %rcx
    jz      .L_tail

.L_vector_loop:
    # Load 4 longs from a into ymm0 (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Broadcast current scalar sum into ymm1 and add to ymm0
    vpbroadcastq %rax, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Inclusive prefix sum within the 4-element vector
    # Step 1: shuffle to get element 1 into position 0, etc.
    # ymm2 = [elem1, elem2, elem3, elem0] (permute 0x39)
    vpermq  $0x39, %ymm0, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0   # now [s0, s0+s1, s1+s2, s2+s3]

    # Step 2: shuffle to get element 2 (now s1+s2) into position 0
    # ymm2 = [elem2 (s1+s2), elem3 (s2+s3), elem0 (s0), elem1] (permute 0x4E)
    vpermq  $0x4E, %ymm0, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0   # now [s0, s0+s1, s0+s1+s2, (s1+s2)+(s2+s3)] – but we only need first 3

    # Step 3: fix the last element. Since the above added wrong, we adjust.
    # Actually, the above two steps produce for the last element: (s1+s2)+(s2+s3) = s1+2*s2+s3, not correct.
    # We need a different approach: use scalar extraction for the last element instead.

    # Simpler: manually compute prefix via scalar extraction for the 4 elements.
    # Extract each element and accumulate.
    # This is the easiest correct method for 4 elements.

    # Save the loaded vector's first element (already has base added) → store directly
    vmovq   %xmm0, %rcx          # rcx = out[0] value
    mov     %rcx, (%rdx)         # out[0] = rcx
    add     %rcx, %rax           # rax = rcx (s0)

    # Get element 1 from ymm0
    vpextrq $1, %xmm0, %rcx      # rcx = elem1 (already + base)
    add     %rax, %rcx           # rcx = s0 + elem1
    mov     %rcx, 8(%rdx)        # out[1] = rcx
    mov     %rcx, %rax           # rax = s1

    # Get element 2 (use vextracti128 + vpextrq)
    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %rcx          # rcx = elem2 (+ base)
    add     %rax, %rcx           # rcx = s1 + elem2
    mov     %rcx, 16(%rdx)       # out[2] = rcx
    mov     %rcx, %rax           # rax = s2

    # Get element 3
    vpextrq $1, %xmm1, %rcx      # rcx = elem3 (+ base)
    add     %rax, %rcx           # rcx = s2 + elem3
    mov     %rcx, 24(%rdx)       # out[3] = rcx
    mov     %rcx, %rax           # rax = s3

    # Advance pointers by 32 bytes
    add     $32, %rsi
    add     $32, %rdx

    # Decrement n_vec, loop if not zero
    dec     %rcx
    jnz     .L_vector_loop

.L_tail:
    # rdi = rem (0..3), rax = current sum
    test    %rdi, %rdi
    jz      .L_done

.L_tail_loop:
    mov     (%rsi), %rcx
    add     %rcx, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_tail_loop

.L_done:
    vzeroupper
    ret
