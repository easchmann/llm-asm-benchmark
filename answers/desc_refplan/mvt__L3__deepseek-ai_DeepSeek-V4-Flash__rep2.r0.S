    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers if needed (not used in this code)

    # Check n == 0 (n >= 1 per spec, but safe)
    testq   %rdi, %rdi
    jz      .Ldone

    # Calculate vector limit: rax = n & -4 (number of columns for 4-wide)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Row index i in r10
    xorl    %r10d, %r10d

.Lrow_loop:
    # if (i >= n) done
    cmpq    %rdi, %r10
    jge     .Ldone

    # Clear ymm2 for dot product (row * y1)
    vxorpd  %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Column index j in r11
    xorl    %r11d, %r11d

    # Vector part: for j < rax, step 4
    cmpq    %rax, %r11
    jge     .Lvec_done

.Lvec_loop:
    # Load A[i][j..j+3] -> ymm4
    vmovupd (%r9,%r11,8), %ymm4

    # Load y_1[j..j+3] -> ymm5
    vmovupd (%rcx,%r11,8), %ymm5

    # ymm2 += A * y1
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Update x2[j..j+3] += A * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    # j += 4
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar sum (horizontal add)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # high+low in lower half

    # Now %xmm2[0] = dot product sum

    # Scalar tail: from r11 (which may be < n) to n-1
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done

    # double a = A[i][j]
    movsd   (%r9,%r11,8), %xmm4

    # sum += a * y_1[j]
    movsd   (%rcx,%r11,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    # x2[j] += a * y_2[i]
    movsd   (%r8,%r10,8), %xmm5   # reload y_2[i] (or keep in scalar)
    mulsd   %xmm5, %xmm4
    addsd   (%rdx,%r11,8), %xmm4
    movsd   %xmm4, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    # x1[i] += sum
    addsd   (%rsi,%r10,8), %xmm2
    movsd   %xmm2, (%rsi,%r10,8)

    # Advance row pointer: A += n * 8
    leaq    (%r9,%rdi,8), %r9

    # Next row
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size mvt, .-mvt
