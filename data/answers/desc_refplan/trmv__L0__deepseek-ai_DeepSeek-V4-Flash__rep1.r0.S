    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xorl    %r8d, %r8d            # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                # if n <= 0 (shouldn't happen) return

    # Precompute row stride in bytes: 8*n
    imulq   $8, %rdi, %rax        # rax = 8*n (row stride)

.Lrow_loop:
    # For row i: compute sum and store to y[i]
    vxorps  %ymm0, %ymm0, %ymm0   # zero accumulated sum
    
    # Compute r11 = (i+1) & -4  (number of vector elements)
    leaq    1(%r8), %r10          # r10 = i+1
    movq    %r10, %r11
    andq    $-4, %r11             # r11 = r10 & -4

    # Vector loop: j = 0 .. r11-1 step 4
    xorl    %r9d, %r9d            # j = 0
    cmpq    %r11, %r9
    jge     .Lvec_done

.Lvec_loop:
    # Load 4 doubles from L[i][j..j+3] and x[j..j+3]
    vmovupd (%rsi,%r9,8), %ymm1   # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1  # L * x
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $4, %r9               # j += 4
    cmpq    %r11, %r9
    jl      .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to scalar: sum lower and upper lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # sum of two doubles
    vmovsd  %xmm0, -8(%rsp)       # store scalar sum (use temp)

    # Scalar tail: j from r11 up to i (inclusive)
    movq    %r11, %r9
.Lscalar_loop:
    cmpq    %r8, %r9              # j > i ?
    jg      .Lscalar_done
    vmovsd  (%rsi,%r9,8), %xmm1   # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1  # L*x
    vaddsd  -8(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, -8(%rsp)       # update sum
    incq    %r9
    jmp     .Lscalar_loop
.Lscalar_done:

    # Store result to y[i]
    vmovsd  -8(%rsp), %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    # Advance to next row: L += 8*n
    addq    %rax, %rsi
    incq    %r8                  # i++
    cmpq    %rdi, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
