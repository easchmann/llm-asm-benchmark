    .text
    .globl gesummv
gesummv:
    # System V: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    # xmm0=alpha, xmm1=beta

    # Save alpha and beta in caller-saved xmm registers (but xmm0/xmm1 are preserved)
    # We will keep them in xmm0 and xmm1 unchanged.
    
    # Compute n & -4 (i.e., n rounded down to multiple of 4) into rax
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n & -4 (number of vector iterations)

    # Initialize row index i = 0 in r10
    xorl    %r10d, %r10d

    # Precompute scalar stride = 8*n into rcx? No, we'll recompute each row.
    # r11 will be the column index; we'll just use rax and rsi/rdx for pointers.

.Lrow_loop:
    cmpq    %r10, %rdi
    jge     .Lrow_ok
    jmp     .Lend

.Lrow_ok:
    # Check if i == n (loop condition)
    cmpq    %rdi, %r10
    jge     .Lend

    # Zero accumulators ymm2 (for A) and ymm3 (for B)
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3

    # Column index j = 0 in r11
    xorl    %r11d, %r11d

    # Vector loop: if rax == 0, skip directly to scalar
    cmpq    $0, %rax
    je      .Lscalar_loop

.Lvector_loop:
    cmpq    %r11, %rax
    jle     .Lvector_done

    # Load x[j..j+3] into ymm4
    vmovupd (%r8, %r11, 8), %ymm4

    # A row: load A[i*n + j .. +3], multiply and add
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # B row: load B[i*n + j .. +3]
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_loop

.Lvector_done:
    # Reduce ymm2 to scalar in xmm2 (use upper/lower halves)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2   # Now xmm2[0] = sum of 4 A products

    # Reduce ymm3 to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3   # Now xmm3[0] = sum of 4 B products

    # Scalar loop for remaining columns (j from rax to n-1)
.Lscalar_loop:
    cmpq    %r11, %rdi
    jle     .Lscalar_done

    # A[i*n + j] * x[j]
    movsd   (%rsi, %r11, 8), %xmm4
    mulsd   (%r8, %r11, 8), %xmm4
    addsd   %xmm4, %xmm2

    # B[i*n + j] * x[j]
    movsd   (%rdx, %r11, 8), %xmm4
    mulsd   (%r8, %r11, 8), %xmm4
    addsd   %xmm4, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    # Write tmp[i] = xmm2 (A sum)
    movsd   %xmm2, (%rcx, %r10, 8)

    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    # We need alpha * xmm2 + beta * xmm3
    # Use xmm4 = alpha * xmm2
    vmovsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    # Use xmm5 = beta * xmm3
    vmovsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9, %r10, 8)

    # Advance row pointers by 8*n
    # stride = n * 8
    shlq    $3, %rdi            # rdi = 8*n
    addq    %rdi, %rsi          # A += 8*n
    addq    %rdi, %rdx          # B += 8*n
    shrq    $3, %rdi            # restore n (just as an aside, not needed further)

    incq    %r10                # i++
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    ret
