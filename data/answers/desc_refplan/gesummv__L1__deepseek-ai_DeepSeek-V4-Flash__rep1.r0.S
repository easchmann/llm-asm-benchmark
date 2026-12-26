    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # Save callee-saved? Not needed: we only use caller-saved regs.

    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Compute rax = n & -4  (number of columns in vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = row index i = 0
    xorl    %r10d, %r10d

    # r11 = column index j (used in loops)

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # Zero accumulators
    vxorpd  %ymm2, %ymm2, %ymm2   # A sum
    vxorpd  %ymm3, %ymm3, %ymm3   # B sum

    # If rax == 0, skip vector loop
    testq   %rax, %rax
    jz      .Lscalar_loop_init

    # Vector loop: j = 0
    xorl    %r11d, %r11d
.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lvector_done

    # Load x[j..j+3]
    vmovupd (%r8,%r11,8), %ymm4

    # A row[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # B row[j..j+3]
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_loop

.Lvector_done:
    # Reduce ymm2 and ymm3 to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    # Now xmm2 has [sum0, sum1], xmm3 has [sum0, sum1]
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2   # xmm2[0] = A_sum
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3   # xmm3[0] = B_sum

    # Copy to xmm4, xmm5 for scalar part
    vmovapd %xmm2, %xmm4
    vmovapd %xmm3, %xmm5
    jmp     .Lscalar_loop_init

.Lscalar_loop_init:
    # Now scalar loop: j = rax (already computed)
    movq    %rax, %r11

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done

    # A[i][j] * x[j]
    movsd   (%rsi,%r11,8), %xmm6
    mulsd   (%r8,%r11,8), %xmm6
    addsd   %xmm6, %xmm4          # accumulate A

    # B[i][j] * x[j]
    movsd   (%rdx,%r11,8), %xmm6
    mulsd   (%r8,%r11,8), %xmm6
    addsd   %xmm6, %xmm5          # accumulate B

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    # Store tmp[i] = A_sum
    movsd   %xmm4, (%rcx,%r10,8)

    # Compute y[i] = alpha*A_sum + beta*B_sum
    vmovsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6   # alpha * A_sum
    vmovsd  %xmm5, %xmm7, %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7   # beta * B_sum
    vaddsd  %xmm6, %xmm7, %xmm7   # result
    movsd   %xmm7, (%r9,%r10,8)

    # Advance A and B pointers by n*8
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   gesummv, .-gesummv
