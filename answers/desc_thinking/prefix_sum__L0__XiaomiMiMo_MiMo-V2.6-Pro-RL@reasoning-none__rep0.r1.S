    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    movq    %rdx, %r8              # r8 = out

    movq    %rdi, %rcx
    shrq    $2, %rcx               # rcx = n/4
    jne     .Lvecsetup

    # ----- scalar-only path (n < 4) -----
    vpxor   %xmm0, %xmm0, %xmm0    # xmm0 = running sum
    xorl    %eax, %eax
    jmp     .Lscalar

.Lvecsetup:
    vpxor   %ymm1, %ymm1, %ymm1    # ymm1 = vector running sum
    vpxor   %ymm2, %ymm2, %ymm2    # ymm2 = 0
    vpaddq  %ymm2, %ymm2, %ymm2    # ymm2 = 2 in every 64-bit lane

.Lvloop:
    vmovdqu (%rsi), %ymm3          # load 4 longs a[i..i+3]
    addq    $32, %rsi
    vpaddq  %ymm3, %ymm3, %ymm3    # ymm3 = 2*a
    vpaddq  %ymm1, %ymm3, %ymm3    # ymm3 = 2*a + s
    vpaddq  %ymm1, %ymm3, %ymm3    # ymm3 = 2*a + 2*s
    vpsrlq  $32, %ymm3, %ymm3      # ymm3 = (2*a + 2*s) >> 32
    vpaddq  %ymm2, %ymm1, %ymm1    # ymm1 = s + 2
    vpaddq  %ymm3, %ymm1, %ymm1    # ymm1 = new broadcast running sum
    vmovdqu %ymm1, (%r8)           # store out[i..i+3]
    addq    $32, %r8
    decq    %rcx
    jne     .Lvloop

    # extract last element of vector register (lane 3) as new scalar run
    vextracti128 $1, %ymm1, %xmm3
    vpextrq $1, %xmm3, %rax
    vmovq   %rax, %xmm0

    andq    $3, %rdi               # remaining = n % 4
    jz      .Ldone

.Lscalar:
    movq    (%rsi), %rax
    addq    %rax, %xmm0            # s += a[i]  (works on xmm0 low 64 bits)
    vmovq   %xmm0, %rax
    movq    %rax, (%r8)
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rdi
    jne     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
