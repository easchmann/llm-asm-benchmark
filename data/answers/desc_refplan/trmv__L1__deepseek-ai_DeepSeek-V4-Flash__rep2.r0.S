/* trmv: y = L * x where L is lower triangular, row-major, n x n */
    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V: rdi=n, rsi=L, rdx=x, rcx=y
    # Use caller-saved registers only.

    xorl    %r8d, %r8d          # i = 0
    xorl    %r9d, %r9d          # j = 0

    # Prepare row advance: 8 bytes * n
    movq    %rdi, %r10          # r10 = n
    shlq    $3, %r10            # r10 = 8*n (bytes per row)

    leaq    (%rsi), %rax        # rowptr = L  (current row pointer)

.Lrow_loop:
    cmpq    %r8, %rdi           # while i < n
    jae     .Lrow_done

    # Clear accumulator ymm0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Number of vector iterations: r11 = floor((i+1)/4)*4
    leaq    1(%r8), %r11        # r11 = i+1
    andq    $-4, %r11           # r11 = (i+1) & ~3

    # Vector loop: j = 0 .. r11-1 step 4
    xorl    %r9d, %r9d
    cmpq    %r9, %r11
    je      .Lscalar_part

.Lvec_loop:
    # Load 4 elements from L[rowptr + 8*j] and x + 8*j
    vmovupd (%rax,%r9,8), %ymm1    # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1  # multiply by x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate

    addq    $4, %r9
    cmpq    %r9, %r11
    jne     .Lvec_loop

    # Reduce ymm0 -> scalar sum
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   # high 128 bits
    vaddpd  %ymm0, %ymm1, %ymm0              # sum high+low
    vhaddpd %ymm0, %ymm0, %ymm0              # horizontal add
    vmovsd  %xmm0, %xmm1, %xmm0              # low 64 bits of xmm0 is the sum
    # The scalar sum is now in xmm0[0]

.Lscalar_part:
    # Scalar tail from j = r11 to i (inclusive)
    movq    %r11, %r9
.Lscalar_loop:
    cmpq    %r8, %r9
    ja      .Lstore_result

    # Load L[rowptr + 8*j] and x[j]
    movsd   (%rax,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %r9
    jmp     .Lscalar_loop

.Lstore_result:
    # y[i] = sum (in xmm0[0])
    movsd   %xmm0, (%rcx,%r8,8)

    # Advance row pointer
    addq    %r10, %rax
    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    vzeroupper
    ret
    .size trmv, .-trmv
