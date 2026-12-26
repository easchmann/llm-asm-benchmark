    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    # %rcx = running carry (sum of all elements processed so far)

    xorl    %ecx, %ecx              # carry = 0
    vpxor   %ymm2, %ymm2, %ymm2    # ymm2 = 0 (for vpalignr)

.Lvec_loop:
    cmpq    $4, %rdi
    jl      .Lscalar_loop

    vmovdqu (%rsi), %ymm0           # load [a0, a1, a2, a3]

    # Add carry to the first element only
    vpextrq  $0, %xmm0, %rax        # rax = a0 (low 64 bits of low 128)
    addq     %rcx, %rax             # rax = a0 + carry
    movq     %rax, %xmm1            # xmm1 = [a0+c, 0] (zero-extended)
    vpblendd $3, %xmm1, %xmm0, %xmm0   # xmm0 = [a0+c, a1, 0, 0]
    vinserti128 $0, %xmm0, %ymm0, %ymm0 # ymm0 = [a0+c, a1, a2, a3]

    # Inclusive parallel scan of 4 elements
    # Step 1: shift right by 1 lane (8 bytes), add
    vpalignr $24, %ymm0, %ymm2, %ymm1   # ymm1 = [0, a0+c, a1, a2]
    vpaddq   %ymm1, %ymm0, %ymm0         # ymm0 = [p0, p1, p2, p3]

    # Step 2: shift right by 2 lanes (16 bytes), add
    vpalignr $16, %ymm0, %ymm2, %ymm1    # ymm1 = [0, 0, p0, p1]
    vpaddq   %ymm1, %ymm0, %ymm0         # ymm0 = [P0, P1, P2, P3]

    # Store 4 results
    vmovdqu %ymm0, (%rdx)

    # Update carry = last element (P3)
    vpermq   $0x33, %ymm0, %ymm0         # move element 3 to position 0
    vpextrq  $0, %xmm0, %rcx             # rcx = P3

    addq  $32, %rsi
    addq  $32, %rdx
    subq  $4,  %rdi
    jmp   .Lvec_loop

.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_iter:
    movq    (%rsi), %rax
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    movq    %rax, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_iter

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
