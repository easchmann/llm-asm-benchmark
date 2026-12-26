.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n, rsi = a, rdx = out

    # Calculate vector loop count (n/4) and scalar remainder (n%4)
    mov     %rdi, %r8           # Save original n in r8
    shr     $2, %rdi            # rdi = n / 4 (vector iterations)
    and     $3, %r8             # r8 = n % 4 (scalar remainder)

    test    %rdi, %rdi
    jz      .L_scalar_only      # Skip vector loop if n < 4

    # Initialize running carry to 0 (in ymm3)
    vxorps  %ymm3, %ymm3, %ymm3
    mov     %rdi, %rcx          # Loop counter in rcx

.L_vector_loop:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0
    addq    $32, %rsi

    # Inclusive prefix sum within the 4-element chunk (ymm0)
    # ymm0 lanes: [a0, a1, a2, a3]
    vextracti128 $1, %ymm0, %xmm1       # xmm1 = [a2, a3] (high 128 bits)
    vpsrldq    $8, %xmm0, %xmm2         # xmm2 = [0, a0] (shift low 128 right by 1 qword)
    vpaddq     %xmm2, %xmm0, %xmm0      # xmm0 = [a0, a0+a1]
    vpunpckhqdq %xmm0, %xmm0, %xmm2     # xmm2 = [a0+a1, a0+a1] (broadcast high qword of xmm0)
    vpaddq     %xmm2, %xmm1, %xmm1      # xmm1 = [a2+a0+a1, a3+a0+a1]
    vpsrldq    $8, %xmm1, %xmm2         # xmm2 = [0, a2+a0+a1]
    vpaddq     %xmm2, %xmm1, %xmm1      # xmm1 = [a2+a0+a1, a3+a2+a0+a1]
    vinserti128 $1, %xmm1, %ymm0, %ymm0 # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running carry from previous chunks
    vpaddq     %ymm3, %ymm0, %ymm0

    # Store results
    vmovdqu    %ymm0, (%rdx)
    addq       $32, %rdx

    # Update running carry: last element of current scanned chunk (lane 3)
    vextracti128 $1, %ymm0, %xmm2       # xmm2 = [sum2, sum3] (high 128 of result)
    vpslldq    $8, %xmm2, %xmm2         # xmm2 = [sum3, 0] (shift left to put sum3 in low qword)
    vpbroadcastq %xmm2, %ymm3           # ymm3 = [sum3, sum3, sum3, sum3] (new carry)

    decq       %rcx
    jnz        .L_vector_loop

.L_scalar_only:
    # Extract final carry to general purpose register for scalar cleanup
    vpextrq    $0, %xmm3, %r9           # r9 = carry (low qword of xmm3)
    mov        %r8, %rcx                # rcx = scalar remainder (0..3)
    test       %rcx, %rcx
    jz         .L_done

.L_scalar_loop:
    movq       (%rsi), %rax             # Load next element
    addq       %r9, %rax                # Add carry
    movq       %rax, (%rdx)             # Store result
    movq       %rax, %r9                # Update carry
    addq       $8, %rsi
    addq       $8, %rdx
    decq       %rcx
    jnz        .L_scalar_loop

.L_done:
    vzeroupper                          # Clean up AVX state
    ret

.size prefix_sum, .-prefix_sum
