.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorq    %rax, %rax            # carry = 0

    # Vector loop (process 4 elements per iteration using AVX2)
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n / 4
    jz      .Lscalar              # if n < 4, skip vector loop

.Lvector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 elements from a
    # Inclusive scan within the vector (Hillis-Steele style)
    vmovdqa %ymm0, %ymm1
    vpslldq $8, %ymm1, %ymm1      # shift left by 1 qword (lane i <- lane i-1)
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqa %ymm0, %ymm1
    vpslldq $16, %ymm1, %ymm1     # shift left by 2 qwords
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqa %ymm0, %ymm1
    vpslldq $24, %ymm1, %ymm1     # shift left by 3 qwords
    vpaddq  %ymm1, %ymm0, %ymm0
    # ymm0 now holds inclusive scan of the 4 loaded elements

    vpbroadcastq %rax, %ymm2      # broadcast carry to all lanes
    vpaddq  %ymm2, %ymm0, %ymm0   # add carry to scanned vector

    vmovdqu %ymm0, (%rdx)         # store to out

    # Extract new carry (last element, lane 3)
    vextracti128 $1, %ymm0, %xmm1 # extract high 128 bits (lanes 2, 3)
    vpextrq      $1, %xmm1, %rax  # extract lane 3 (high 64 bits of xmm1)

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
