    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V ABI: rdi=n, rsi=a, rdx=out
    # n >= 1, a and out do not overlap

    mov     %rdi, %rax            # rax = n
    mov     %rax, %rcx
    shr     $2, %rcx              # rcx = n / 4 (main loop count)
    and     $3, %rax              # rax = n % 4 (scalar remainder)

    # Initialize carry broadcast to zero
    vxorps  %xmm4, %xmm4, %xmm4   # xmm4 = [0, 0]

    # ---- Main loop: process 4 elements per iteration ----
    test    %rcx, %rcx
    jz      .Lscalar

.Lmain:
    # Load 4 elements as two 128-bit chunks
    vmovdqu (%rsi), %xmm1         # [a0, a1]
    vmovdqu 16(%rsi), %xmm2       # [a2, a3]
    add     $32, %rsi

    # Intra-half prefix sum: [a0,a1] -> [a0, a0+a1]
    movdqa  %xmm1, %xmm3
    pslldq  $8, %xmm3             # xmm3 = [0, a0]
    vpaddq  %xmm3, %xmm1, %xmm1   # [a0, a0+a1]

    # Intra-half prefix sum: [a2,a3] -> [a2, a2+a3]
    movdqa  %xmm2, %xmm3
    pslldq  $8, %xmm3             # xmm3 = [0, a2]
    vpaddq  %xmm3, %xmm2, %xmm2   # [a2, a2+a3]

    # Broadcast high qword of xmm1 (a0+a1) to both lanes
    movdqa  %xmm1, %xmm3
    psrldq  $8, %xmm3             # xmm3 = [a0+a1, 0]
    punpcklqdq %xmm3, %xmm3       # xmm3 = [a0+a1, a0+a1]
    vpaddq  %xmm3, %xmm2, %xmm2   # [a0+a1+a2, a0+a1+a2+a3]

    # Add carry to both halves
    vpaddq  %xmm4, %xmm1, %xmm1   # [carry+a0, carry+a0+a1]
    vpaddq  %xmm4, %xmm2, %xmm2   # [carry+s02, carry+s03]

    # Store results
    vmovdqu %xmm1, (%rdx)
    vmovdqu %xmm2, 16(%rdx)
    add     $32, %rdx

    # Update carry: new_carry = high qword of xmm2
    movdqa  %xmm2, %xmm3
    psrldq  $8, %xmm3             # xmm3 = [new_carry, 0]
    punpcklqdq %xmm3, %xmm3       # xmm3 = [new_carry, new_carry]
    movdqa  %xmm3, %xmm4          # xmm4 = new carry broadcast

    dec     %rcx
    jnz     .Lmain

    # ---- Scalar remainder: process n%4 elements ----
.Lscalar:
    movq    %xmm4, %r9            # r9 = carry
    test    %rax, %rax
    jz      .Lend

.Lscalar_loop:
    movq    (%rsi), %r8
    add     %r9, %r8
    movq    %r8, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    mov     %r8, %r9
    dec     %rax
    jnz     .Lscalar_loop

.Lend:
    ret

    .size prefix_sum, .-prefix_sum
