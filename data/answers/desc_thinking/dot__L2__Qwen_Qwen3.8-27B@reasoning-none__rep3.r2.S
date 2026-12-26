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

    # We'll use AVX with ymm registers (256-bit, 4 doubles each)
    # Process 4 doubles per iteration with one ymm load each

    # Initialize accumulators to zero
    vpxor   %ymm0, %ymm0, %ymm0    # acc0: 4 partial sums
    vpxor   %ymm1, %ymm1, %ymm1    # not needed, but keep clean

    # Compute remainder: n % 4
    mov     %r12, %r11
    and     $3, %r11               # r11 = n % 4 (0 to 3)

    # Pointer setup
    lea     (%r13), %rsi          # ptr_x
    lea     (%r14), %rdx          # ptr_y

    # Scalar accumulator for remainder
    vxorpd  %xmm2, %xmm2, %xmm2

    # Process remainder first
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
    # Main loop: process (n - remainder) / 4 groups of 4 doubles each
    mov     %r12, %r15
    and     $-4, %r15              # r15 = number of elements in main loop
    shr     $2, %r15               # r15 = number of iterations (groups of 4)

    test    %r15, %r15
    jz      .main_loop_done

.main_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    add     $32, %rsi
    add     $32, %rdx
    dec     %r15
    jnz     .main_loop

.main_loop_done:
    # Reduce %ymm0: sum all 4 lanes
    # ymm0 = [s0, s1, s2, s3]
    # Extract high 128 bits: [s2, s3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    # Low 128 bits: [s0, s1] in xmm0 (via vmovapd)
    vmovapd     %xmm0, %xmm0        # ensure xmm0 = low 128 bits [s0, s1]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [s0+s2, s1+s3]

    # Add the two elements in xmm0
    # Shuffle: get [s1+s3, s1+s3]
    vmovshd     %xmm0, %xmm0, %xmm1 # xmm1 = [s1+s3, s1+s3]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [s0+s2+s1+s3, ...]

    # Add scalar remainder sum
    vaddsd      %xmm2, %xmm0, %xmm0

    vzeroupper

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size   dot, . - dot
    .section .note.GNU-stack,"",@progbits
