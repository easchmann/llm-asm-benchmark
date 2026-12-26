.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V AMD64 ABI):
    # RDI = n (long)
    # XMM0 = alpha (double)
    # XMM1 = beta (double)
    # RSI = A (const double*)
    # RDX = B (const double*)
    # RCX = tmp (double*)
    # R8  = x (const double*)
    # R9  = y (double*)

    # Copy base pointers for row access
    mov     %rsi, %r10          # R10 = current row of A
    mov     %rdx, %r11          # R11 = current row of B

    xor     %rax, %rax          # i = 0

.Louter_loop:
    # Zero vector accumulators for A·x and B·x
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Number of 4-element chunks
    mov     %rdi, %rdx
    shr     $2, %rdx            # RDX = n / 4
    xor     %rsi, %rsi          # j = 0
    test    %rdx, %rdx
    jz      .Lscalar_start

.Lvector_loop:
    vmovupd (%r8,%rsi,8), %ymm4         # load 4 x elements
    vmovupd (%r10,%rsi,8), %ymm5        # load 4 A elements
    vmovupd (%r11,%rsi,8), %ymm6        # load 4 B elements
    vmulpd  %ymm4, %ymm5, %ymm5         # A * x
    vmulpd  %ymm4, %ymm6, %ymm6         # B * x
    vaddpd  %ymm5, %ymm2, %ymm2         # accumulate sumA
    vaddpd  %ymm6, %ymm3, %ymm3         # accumulate sumB
    add     $4, %rsi
    dec     %rdx
    jnz     .Lvector_loop

.Lscalar_start:
    # Horizontal sum of ymm2 (sumA) -> xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd   %xmm4, %xmm2, %xmm2
    vhaddpd  %xmm2, %xmm2, %xmm2

    # Horizontal sum of ymm3 (sumB) -> xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd   %xmm4, %xmm3, %xmm3
    vhaddpd  %xmm3, %xmm3, %xmm3

.Lscalar_loop:
    cmp     %rsi, %rdi
    jge     .Lend_inner
    vmovsd  (%r8,%rsi,8), %xmm4
    vmovsd  (%r10,%rsi,8), %xmm5
    vmovsd  (%r11,%rsi,8), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm3, %xmm3
    inc     %rsi
    jmp     .Lscalar_loop

.Lend_inner:
    # xmm2 = sumA, xmm3 = sumB
    vmulsd  %xmm0, %xmm2, %xmm4         # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm5         # beta * sumB
    vaddsd  %xmm5, %xmm4, %xmm4         # y[i] = alpha*sumA + beta*sumB
    vmovsd  %xmm2, (%rcx,%rax,8)        # tmp[i] = sumA
    vmovsd  %xmm4, (%r9,%rax,8)         # y[i] = result

    # Advance to next row (each row is n doubles = n*8 bytes)
    lea     (%r10,%rdi,8), %r10
    lea     (%r11,%rdi,8), %r11

    inc     %rax
    cmp     %rax, %rdi
    jl      .Louter_loop

    ret

.size gesummv, .-gesummv
