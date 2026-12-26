.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    movq    %rdi, %rcx            # rcx = n
    xorq    %r8, %r8              # running sum = 0

    cmpq    $4, %rcx
    jl      .Lscalar_loop         # if n < 4, go to scalar

.Lvector_loop:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Inclusive scan within the 4-element chunk (ymm0 = [a0,a1,a2,a3])
    vpslldq $8, %ymm0, %ymm1      # shift right by 1 element within each 128-bit lane
    vpaddq  %ymm1, %ymm0, %ymm0   # ymm0 = [a0, a0+a1, a2, a2+a3]

    # Propagate sum of first lane to second lane
    vextracti128 $0, %ymm0, %xmm1     # xmm1 = low 128 = [a0, a0+a1]
    vpsrldq      $8, %xmm1, %xmm1     # xmm1 = [0, a0+a1]
    vpbroadcastq %xmm1, %xmm1         # xmm1 = [a0+a1, a0+a1]
    vextracti128 $1, %ymm0, %xmm2     # xmm2 = high 128 = [a2, a2+a3]
    vpaddq       %xmm1, %xmm2, %xmm2  # xmm2 = [a2+a0+a1, a2+a3+a0+a1]
    vinserti128  $1, %xmm2, %ymm0, %ymm0  # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum to all four elements
    vmovq   %r8, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq  %ymm3, %ymm0, %ymm0

    # Store results
    vmovdqu %ymm0, (%rdx)

    # Update running sum = last element of ymm0 (element 3)
    vextracti128 $1, %ymm0, %xmm4
    vpsrldq      $8, %xmm4, %xmm4
    vmovq        %xmm4, %r8

    # Advance pointers and counter
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvector_loop

.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_iter:
    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r8
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_iter

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
