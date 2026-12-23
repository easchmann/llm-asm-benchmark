.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorq    %rax, %rax            # carry = 0

    # Vector loop (process 4 elements per iteration using AVX2 256-bit load/store, 128-bit integer math)
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n / 4
    jz      .Lscalar              # if n < 4, skip vector loop

.Lvector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 elements from a (AVX 256-bit load)
    vextractf128 $1, %ymm0, %xmm1 # extract high 128 bits (lanes 2,3) -> xmm1
    # xmm0 already holds low 128 bits (lanes 0,1)

    # Broadcast carry (RAX) to xmm4 [carry, carry]
    vmovq   %rax, %xmm4
    vpunpcklqdq %xmm4, %xmm4, %xmm4

    # Process Low Lane (xmm0: a0, a1) -> Inclusive scan [a0, a0+a1]
    vmovdqa %xmm0, %xmm2
    vpsrldq $8, %xmm2, %xmm2      # shift right by 1 qword -> [0, a0]
    vpaddq  %xmm2, %xmm0, %xmm0   # xmm0 = [a0, a0+a1]
    vpaddq  %xmm4, %xmm0, %xmm0   # add carry -> [a0+C, a0+a1+C]

    # Extract carry-out from low lane (high qword of xmm0) for high lane
    vpextrq $1, %xmm0, %r8        # r8 = a0+a1+C

    # Process High Lane (xmm1: a2, a3) -> Inclusive scan [a2, a2+a3]
    vmovdqa %xmm1, %xmm3
    vpsrldq $8, %xmm3, %xmm3      # shift right by 1 qword -> [0, a2]
    vpaddq  %xmm3, %xmm1, %xmm1   # xmm1 = [a2, a2+a3]
    vpaddq  %xmm4, %xmm1, %xmm1   # add carry -> [a2+C, a2+a3+C]

    # Broadcast low-lane carry-out (r8) to xmm5 [C0, C0]
    vmovq   %r8, %xmm5
    vpunpcklqdq %xmm5, %xmm5, %xmm5

    # Add low-lane carry-out to high lane
    vpaddq  %xmm5, %xmm1, %xmm1   # xmm1 = [a0+a1+a2+C, a0+a1+a2+a3+C]

    # Combine halves and store
    vinsertf128 $1, %xmm1, %ymm0, %ymm0 # ymm0 = [xmm0, xmm1]
    vmovdqu %ymm0, (%rdx)         # store 4 elements to out (AVX 256-bit store)

    # Extract new carry (last element, high qword of xmm1) for next iteration
    vpextrq $1, %xmm1, %rax       # rax = new carry

    addq    $32, %rsi             # advance a pointer (4 * 8)
    addq    $32, %rdx             # advance out pointer
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar:
    # Scalar remainder loop (n % 4 elements)
    movq    %rdi, %rcx
    andq    $3, %rcx              # rcx = n % 4
    jz      .Lend

.Lscalar_loop:
    addq    (%rsi), %rax          # carry += a[i]
    movq    %rax, (%rdx)          # out[i] = carry
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
