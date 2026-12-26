.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (long)
    # rsi = a (const long*)
    # rdx = out (long*)

    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4 (number of vector iterations)
    xor     %rax, %rax            # rax = carry (prefix sum up to current chunk), initially 0
    test    %rcx, %rcx
    jz      .L_scalar_start       # Skip vector loop if n < 4

.L_vector_loop:
    # Load 4 elements (32 bytes) from input
    vmovdqu (%rsi), %ymm0

    # Split YMM into two XMM lanes (low and high 128-bit)
    vextracti128 $0, %ymm0, %xmm1     # xmm1 = elements 0,1
    vextracti128 $1, %ymm0, %xmm2     # xmm2 = elements 2,3

    # Inclusive scan within low lane (2 elements)
    vpslldq   $8, %xmm1, %xmm3        # xmm3 = [0, xmm1[0]]
    vpaddq    %xmm3, %xmm1, %xmm1     # xmm1 = [a0, a0+a1]

    # Inclusive scan within high lane (2 elements)
    vpslldq   $8, %xmm2, %xmm3        # xmm3 = [0, xmm2[0]]
    vpaddq    %xmm3, %xmm2, %xmm2     # xmm2 = [a2, a2+a3]

    # Broadcast carry to vector register
    vpbroadcastq %rax, %xmm3          # xmm3 = [carry, carry]

    # Add carry to both lanes
    vpaddq    %xmm3, %xmm1, %xmm1
    vpaddq    %xmm3, %xmm2, %xmm2

    # Merge lanes back into YMM
    vinserti128 $0, %xmm1, %ymm0, %ymm0
    vinserti128 $1, %xmm2, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, (%rdx)

    # Update carry = last element of the processed chunk (xmm2[1])
    vpextrq   $1, %xmm2, %rax

    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .L_vector_loop

.L_scalar_start:
    # Handle remaining 0-3 elements (n % 4)
    mov     %rdi, %rcx
    and     $3, %rcx                  # rcx = n % 4
    jz      .L_end

.L_scalar_loop:
    mov     (%rsi), %r8               # Load a[i]
    add     %r8, %rax                 # carry += a[i]
    mov     %rax, (%rdx)              # Store out[i]
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .L_scalar_loop

.L_end:
    ret

.size prefix_sum, .-prefix_sum
