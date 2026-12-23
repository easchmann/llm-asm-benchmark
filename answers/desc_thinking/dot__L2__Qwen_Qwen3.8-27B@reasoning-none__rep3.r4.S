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
    push    %r15

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = x
    mov     %rdx, %r14          # r14 = y

    # We'll use AVX with ymm registers (256-bit, 4 doubles each)
    # Process 4 doubles per iteration

    # Initialize accumulator to zero
    vpxor   %ymm0, %ymm0, %ymm0    # acc: 4 partial sums

    # Pointer setup
    mov     %r13, %rsi              # ptr_x
    mov     %r14, %rdx              # ptr_y

    # Compute number of full 4-element groups
    mov     %r12, %r15
    shr     $2, %r15                 # r15 = n / 4 (integer division)

    # Main loop: process (n / 4) groups of 4 doubles each
    test    %r15, %r15
    jz      .main_loop_done

.main_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $32, %rsi
    add     $32, %rdx
    dec     %r15
    jnz     .main_loop

.main_loop_done:
    # Process remaining elements (n % 4)
    mov     %r12, %r11
    and     $3, %r11                 # r11 = n % 4 (0 to 3)

    test    %r11, %r11
    jz      .scalar_done

.scalar_loop:
    vmovsd  (%rsi), %xmm3
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3

    # Add scalar result into the lowest lane of the accumulator
    # We need to add xmm3 into ymm0 lane 0
    vmovapd %xmm3, %xmm5
    vinsertf128 $0, %xmm5, %ymm0, %ymm6
    vextractf128 $0, %ymm0, %xmm7
    vaddpd    %xmm5, %xmm7, %xmm7
    vinsertf128 $0, %xmm7, %ymm6, %ymm0

    add     $8, %rsi
    add     $8, %rdx
    dec     %r11
    jnz     .scalar_loop

.scalar_done:
    # Reduce %ymm0: sum all 4 lanes
    # ymm0 = [s0, s1, s2, s3]
    # Extract high 128 bits: [s2, s3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    # Low 128 bits: [s0, s1] in xmm0
    vmovapd     %xmm0, %xmm0        # ensure xmm0 = low 128 bits [s0, s1]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [s0+s2, s1+s3]

    # Add the two elements in xmm0
    # Shuffle: get [s1+s3, s1+s3]
    vshufpd   $1, %xmm0, %xmm0, %xmm1 # xmm1 = [s1+s3, s1+s3]
    vaddpd    %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2+s1+s3, ...]

    vzeroupper

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size   dot, . - dot
    .section .note.GNU-stack,"",@progbits
