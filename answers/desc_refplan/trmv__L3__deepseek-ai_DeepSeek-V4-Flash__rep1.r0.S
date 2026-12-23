    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers (none used in this plan)
    # Enter with:
    #   rdi = n
    #   rsi = L (row-major)
    #   rdx = x
    #   rcx = y

    xorq    %r8, %r8            # i = 0
    leaq    (%rdi,%rdi,8), %r10 # 8*n bytes per row? Actually multiply by 8: use leaq
    # Actually 8*n = n*8, can compute with imul or lea with scaling
    # Let's compute 8*n into r11 for row stride.
    movq    %rdi, %r11
    shlq    $3, %r11            # r11 = 8*n (bytes per row)

    # Outer loop over rows
.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # i in r8
    leaq    1(%r8), %r10        # r10 = i+1
    movq    %r10, %r9           # will be used for scalar loop
    # r11 is row stride already

    # Clear ymm0 accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Compute vectorization count: r10 & -4
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = number of elements for vector part (multiple of 4)
    # r11 is used, but we lost the row stride! Let's store row stride elsewhere.
    # Instead, we'll keep row stride in a register, e.g., rax
    movq    %rdi, %rax
    shlq    $3, %rax            # rax = 8*n (row stride)

    # Vector part
    xorq    %r9, %r9            # j = 0
.Lvec_loop:
    cmpq    %r11, %r9
    jge     .Lvec_done

    # Load L[i][j..j+3] from rsi + 8*j
    vmovupd (%rsi,%r9,8), %ymm1
    # Multiply by x[j..j+3] from rdx + 8*j
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to a scalar sum (sum of 4 doubles)
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   # high lane to low lane
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0          # horizontal add within 128-bit half
    vmovsd  %xmm0, %xmm0, %xmm1          # duplicate? Not needed, we have sum in low 64 bits
    
    # Now scalar remainder: from j = r11 (multiple of 4) to i (inclusive)
    movq    %r11, %r9
.Lscalar_loop:
    cmpq    %r10, %r9          # compare j to i+1
    jge     .Lscalar_done

    # Load L[i][j] and x[j]
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %r9
    jmp     .Lscalar_loop

.Lscalar_done:
    # Store result y[i]
    movsd   %xmm0, (%rcx,%r8,8)

    # Advance row pointer to next row: L += 8*n
    addq    %rax, %rsi          # rax still holds 8*n

    # Increment i
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
