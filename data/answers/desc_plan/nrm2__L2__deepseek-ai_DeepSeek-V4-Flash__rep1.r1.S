.globl nrm2
.type nrm2, @function

nrm2:
    # Input: rdi = n, rsi = ptr to x
    # Output: xmm0 = sqrt(sum(x[i]^2))

    # Save original rsi (we'll need it for remainder handling)
    # We'll use rdx as an index/counter instead of modifying rsi
    push %rsi

    # Initialize scalar accumulator in xmm8
    vxorpd %xmm8, %xmm8, %xmm8

    # Check if n >= 4
    cmp $4, %rdi
    jl .Lscalar_only

    # Main loop: process 4 doubles at a time (AVX2)
    mov %rdi, %rax
    shr $2, %rax                  # rax = floor(n/4)

    # Use two YMM accumulators for better ILP
    vxorpd %ymm9, %ymm9, %ymm9    # accumulator 1
    vxorpd %ymm10, %ymm10, %ymm10 # accumulator 2

    # Loop over 4-element blocks
.Lmain_loop:
    test %rax, %rax
    jz .Lmain_done

    # Load 4 doubles from current rsi
    vmovupd (%rsi), %ymm11
    vmulpd %ymm11, %ymm11, %ymm11
    vaddpd %ymm11, %ymm9, %ymm9

    dec %rax
    jz .Lmain_done

    # Load next 4 doubles
    vmovupd 32(%rsi), %ymm11
    vmulpd %ymm11, %ymm11, %ymm11
    vaddpd %ymm11, %ymm10, %ymm10

    add $64, %rsi
    dec %rax
    jnz .Lmain_loop

.Lmain_done:
    # Combine accumulators
    vaddpd %ymm9, %ymm10, %ymm9

    # Horizontal sum of 4 lanes
    vextractf128 $1, %ymm9, %xmm11
    vaddpd %xmm11, %xmm9, %xmm9
    vhaddpd %xmm9, %xmm9, %xmm9
    # xmm9[0] now has total from main loop
    vmovsd %xmm9, %xmm8, %xmm8

    # Handle remainder: n % 4
    mov %rdi, %rcx
    and $3, %rcx                  # rcx = n % 4

    cmp $2, %rcx
    jl .Lrem1

    # Process 2 doubles with SSE
    vmovupd (%rsi), %xmm11
    vmulpd %xmm11, %xmm11, %xmm11
    vaddpd %xmm11, %xmm8, %xmm8
    add $16, %rsi
    sub $2, %rcx
    jz .Ldone

.Lrem1:
    # Process 1 double (if remainder is 1)
    test %rcx, %rcx
    jz .Ldone
    movsd (%rsi), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm8

    jmp .Ldone

.Lscalar_only:
    # n < 4: handle all elements scalar
    mov %rdi, %rcx
    vxorpd %xmm8, %xmm8, %xmm8
.Lscalar_loop:
    test %rcx, %rcx
    jz .Ldone
    movsd (%rsi), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm8
    add $8, %rsi
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    # Take square root
    sqrtsd %xmm8, %xmm0

    # Restore rsi (not strictly required but clean)
    pop %rsi
    ret

.size nrm2, .-nrm2
