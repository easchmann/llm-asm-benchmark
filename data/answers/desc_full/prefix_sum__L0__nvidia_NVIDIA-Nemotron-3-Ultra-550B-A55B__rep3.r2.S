.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorq    %rax, %rax            # carry = 0

    # Vector loop (process 4 elements per iteration using AVX 256-bit load/store, SSE2/AVX 128-bit integer math)
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n / 4
    jz      .Lscalar              # if n < 4, skip vector loop

.Lvector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 elements from a (AVX 256-bit load)
    vextractf128 $1, %ymm0, %xmm1 # extract high 128 bits (lanes 2,3) -> xmm1
    # xmm0 already holds low 128 bits (lanes 0,1)

    # Inclusive scan on low half (xmm0: 2 elements)
    vmovdqa %xmm0, %xmm2
    vpslldq $8, %xmm2, %xmm2      # shift left by 1 qword
    vpaddq  %xmm2, %xmm0, %xmm0   # xmm0 = [a0, a0+a1]

    # Inclusive scan on high half (xmm1: 2 elements)
    vmovdqa %xmm1, %xmm3
    vpslldq $8, %xmm3, %xmm3      # shift left by 1 qword
    vpaddq  %xmm3, %xmm1, %xmm1   # xmm1 = [a2, a2+a3]

    # Add carry to both halves
    vmovq   %rax, %xmm4           # broadcast carry to xmm4 low qword (high zeroed)
    vpunpcklqdq %xmm4, %xmm4, %xmm4 # xmm4 = [carry, carry]
    vpaddq  %xmm4, %xmm0, %xmm0
    vpaddq  %xmm4, %xmm1, %xmm1

    # Propagate sum of first half (high qword of xmm0) to second half (xmm1)
    vmovdqa %xmm0, %xmm5
    vpslldq $8, %xmm5, %xmm5      # shift left by 1 qword -> [xmm0_high, 0]
    vpunpcklqdq %xmm5, %xmm5, %xmm5 # xmm5 = [xmm0_high, xmm0_high]
    vpaddq  %xmm5, %xmm1, %xmm1   # xmm1 += xmm0_high

    # Combine halves and store
    vinsertf128 $1, %xmm1, %ymm0, %ymm0 # ymm0 = [xmm0, xmm1]
    vmovdqu %ymm0, (%rdx)         # store 4 elements to out (AVX 256-bit store)

    # Extract new carry (last element, high qword of xmm1)
    vpsrldq $8, %xmm1, %xmm5      # shift right by 8 bytes -> high qword of xmm1 moves to low qword of xmm5
    vmovq   %xmm5, %rax           # rax = new carry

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
