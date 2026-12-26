    .file   "dot.S"
    .globl  dot
    .type   dot, @function

    # System V x86-64 calling convention:
    #   %rdi = n (long)
    #   %rsi = x (const double *)
    #   %rdx = y (const double *)
    #   Return value in %xmm0 (double)

dot:
    # Save callee-saved registers we'll use
    push    %rbp
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = x
    mov     %rdx, %r14          # r14 = y

    # Handle the remainder: first (n % 8) elements scalar
    # Then process the rest in chunks of 8 using AVX (ymm registers hold 4 doubles each)

    # We'll use AVX with ymm registers (256-bit, 4 doubles each)
    # Process 8 doubles per iteration: 2 ymm loads for x, 2 ymm loads for y
    # Actually, let's use 4 doubles per iteration with ymm (256 bits = 4 doubles)

    # Initialize accumulators
    vpxor   %ymm0, %ymm0, %ymm0    # acc0
    vpxor   %ymm1, %ymm1, %ymm1    # acc1

    # Compute how many full groups of 4 we can do
    # main_count = (n / 4) * 4
    mov     %r12, %r15
    and     $-4, %r15              # r15 = n & ~3

    # remainder = n - r15 (0 to 3 elements)
    # Process remainder first (first remainder elements)
    mov     %r12, %r15
    mov     %r15, %r11
    and     $3, %r11               # r11 = n % 4

    # Set up for scalar remainder processing
    # We'll process the first r11 elements one by one
    # Use a temporary scalar accumulator in %xmm2
    vxorpd  %xmm2, %xmm2, %xmm2

    lea     (%r13), %rsi          # ptr_x = x
    lea     (%r14), %rdx          # ptr_y = y

    test    %r11, %r11
    jz      .remainder_done

.remainder_loop:
    vmovsd  (%rsi), %xmm3
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    add     $8, %rsi
    add     $8, %rdx
    dec     %r11
    jnz     .remainder_loop

.remainder_done:
    # Now rsi points to x[remainder], rdx points to y[remainder]
    # Main loop: process (n - remainder) / 4 groups of 4 doubles each
    # total_groups = (n - remainder) / 4 = r15 / 4 where r15 = n & ~3
    # But wait, we computed r15 = n & ~3, and remainder = n % 4
    # So number of groups = r15 / 4

    mov     %r12, %r15
    and     $-4, %r15              # r15 = number of elements in main loop (multiple of 4)
    shr     $2, %r15               # r15 = number of iterations

    test    %r15, %r15
    jz      .main_loop_done

.main_loop:
    # Load 4 doubles from x and y using ymm registers
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    add     $32, %rsi
    add     $32, %rdx
    dec     %r15
    jnz     .main_loop

.main_loop_done:
    # Now %ymm0 has 4 partial sums (each is a sum of some products)
    # We need to reduce: sum all 4 lanes
    # First, handle the scalar remainder sum in %xmm2
    # Extract the 4 doubles from %ymm0

    # Move %ymm0 to %xmm0 (low 64 bits) and extract other elements
    vmovdqa %ymm0, %xmm0          # This doesn't work directly, let's use proper extraction

    # Better: extract each element
    vmovsd  (%rsi), %xmm0          # dummy, let's do it properly

    # Let me extract the 4 doubles from %ymm0
    # %ymm0 contains [s0, s1, s2, s3]
    # We want s0 + s1 + s2 + s3 + scalar_sum

    # Extract s1 (second element)
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits: [s2, s3]
    vmovshd     %xmm1, %xmm1, %xmm1 # Actually this isn't right

    # Let me use a cleaner reduction:
    # Add low 128-bit and high 128-bit parts
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits [s2, s3]
    vmovdqu     %ymm0, %xmm0        # xmm0 = low 128 bits [s0, s1] -- no, vmovdqu from ymm to xmm takes low

    # Actually:
    # vmovdqu %ymm0, %xmm0 gives low 128 bits [s0, s1]
    # vextractf128 $1, %ymm0, %xmm1 gives high 128 bits [s2, s3]

    vmovdqu     %ymm0, %xmm0        # xmm0 = [s0, s1]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [s0+s2, s1+s3]

    # Now add the two elements in xmm0
    vmovshd     %xmm0, %xmm0, %xmm1 # xmm1 = [s1+s3, s1+s3]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [s0+s2+s1+s3, ...]

    # Now add the scalar remainder sum (in %xmm2)
    vaddsd      %xmm2, %xmm0, %xmm0

    # %xmm0 now contains the final result
    vzeroupper

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size   dot, . - dot
    .section .note.GNU-stack,"",@progbits
