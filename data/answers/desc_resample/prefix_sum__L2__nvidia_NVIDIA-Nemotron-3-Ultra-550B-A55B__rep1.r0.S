.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n (count)
    # RSI = a (input pointer)
    # RDX = out (output pointer)

    # Compute vector iteration count (n/4) and remainder (n%4)
    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4
    and     $3, %rdi              # rdi = n % 4 (reuse rdi for remainder)

    # Initialize vector registers
    vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = zero constant
    vpxor   %ymm1, %ymm1, %ymm1   # ymm1 = running carry (broadcasted), initially 0

    test    %rcx, %rcx
    jz      .L_scalar_loop        # Skip vector loop if n < 4

.L_vector_loop:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Inclusive prefix scan within the vector (4 lanes)
    # Step 1: add lane i-1 (stride 1)
    vpalignr $8, %ymm2, %ymm0, %ymm3   # ymm3 = [0, a0, a1, a2]
    vpaddq   %ymm3, %ymm0, %ymm0       # ymm0 = [a0, a0+a1, a1+a2, a2+a3]

    # Step 2: add lane i-2 (stride 2)
    vpalignr $16, %ymm2, %ymm0, %ymm3  # ymm3 = [0, 0, a0, a0+a1]
    vpaddq   %ymm3, %ymm0, %ymm0       # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add carry from previous vector
    vpaddq   %ymm1, %ymm0, %ymm0

    # Store results
    vmovdqu  %ymm0, (%rdx)

    # Update carry: broadcast last lane (lane 3) to all lanes of ymm1
    vpermq   $0xFF, %ymm0, %ymm1       # 0xFF selects source lane 3 for all destinations

    # Advance pointers
    add      $32, %rsi
    add      $32, %rdx

    dec      %rcx
    jnz      .L_vector_loop

.L_scalar_loop:
    # Handle remaining 0-3 elements
    test     %rdi, %rdi
    jz       .L_done

    # Extract scalar carry from vector register (lane 0 of ymm1)
    vpextrq  $0, %xmm1, %rax

.L_scalar_iter:
    mov      (%rsi), %rcx       # Load input
    add      %rax, %rcx         # Add carry
    mov      %rcx, (%rdx)       # Store output
    mov      %rcx, %rax         # Update carry
    add      $8, %rsi
    add      $8, %rdx
    dec      %rdi
    jnz      .L_scalar_iter

.L_done:
    ret

.size prefix_sum, .-prefix_sum
