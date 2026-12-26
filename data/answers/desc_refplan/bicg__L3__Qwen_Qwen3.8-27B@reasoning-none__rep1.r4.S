    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments (System V x86-64):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r

    movq    8(%rsp), %r10          # r -> r10

    # r12 = A base pointer
    movq    %rdx, %r12
    # r11 = m & -4
    movq    %rdi, %r11
    andq    $-4, %r11

    # Step 1: Clear s[0..m-1] to zero
    # Vector part: 4 doubles at a time
    xorq    %rax, %rax             # rax = j = 0

.Lclear_vec:
    cmpq    %r11, %rax
    jge     .Lclear_scalar
    # ymm0 = 0.0
    vpxor   %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vec

.Lclear_scalar:
    # rax = r11 = m & -4, which is the start of the scalar part
    movq    %r11, %rax
.Lclear_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lclear_done
    # xmm0 = 0.0
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lclear_scalar_loop
.Lclear_done:

    # Step 2: Process each row
    # r12 = A (current row pointer)
    # rsi = n (row count)
    # r10 = r (current r[i])
    # r8  = q (current q[i])
    # rcx = s (pointer to s)
    # r9  = p (pointer to p)

.Lrow_loop:
    testq   %rsi, %rsi
    jle     .Ldone

    # ymm2 = accumulator for dot product = 0
    vpxor   %ymm2, %ymm2, %ymm2

    # Load r[i] into ymm3 (broadcast)
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Vector part: j from 0 to r11-1 step 4
    xorq    %rax, %rax             # rax = 0 (column index)

.Lrow_vec:
    cmpq    %r11, %rax
    jge     .Lrow_scalar

    # Load A[i][j..j+3]
    vmovupd (%r12,%rax,8), %ymm0

    # Load p[j..j+3]
    vmovupd (%r9,%rax,8), %ymm1

    # ymm2 += ymm0 * ymm1
    vmulpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm3, %ymm0, %ymm5
    vmovupd (%rcx,%rax,8), %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vec

.Lrow_scalar:
    # Reduce ymm2 to scalar in xmm2
    # ymm2 = [d0, d1, d2, d3]
    # Add upper 128 bits to lower 128 bits
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = upper 128 bits [d2, d3]
    vaddpd   %xmm0, %xmm2, %xmm2    # xmm2 = [d0+d2, d1+d3]
    # Now add the two elements in xmm2
    # Unpack high/low or just use addps trick
    # xmm2 = [x0, x1], we want x0 + x1
    # Use shufpd to put x1 in both lanes, then add
    # Simpler: vaddsd with self won't work directly for cross-lane
    # Let's use: vaddpd with a shuffled version
    # Or just: extract high 64-bit and add
    # vextractf128 is not needed again, we can use:
    # shufpd $1, %xmm2, %xmm2, %xmm0  # xmm0 = [x1, x1]
    # vaddsd %xmm0, %xmm2, %xmm2     # x0 + x1
    # But that's 2 instructions. Alternative:
    # vextractf128 $1, %xmm2, %xmm0  -> no, that's 64-bit
    # Let's just do:
    # movhpd %xmm2, %xmm0  # xmm0 = upper 64 bits
    # vaddsd %xmm0, %xmm2, %xmm2
    movhpd  %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

    # rax = r11 = starting scalar index
    movq    %r11, %rax
.Lrow_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lrow_store_q

    # Load A[i][j]
    vmovsd  (%r12,%rax,8), %xmm0
    # Load p[j]
    vmovsd  (%r9,%rax,8), %xmm1
    # Multiply
    vmulsd  %xmm1, %xmm0, %xmm0
    # Add to accumulator
    vaddsd  %xmm0, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    vmulsd  %xmm3, %xmm0, %xmm1    # xmm1 = A[i][j] * r[i]
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)

    addq    $1, %rax
    jmp     .Lrow_scalar_loop

.Lrow_store_q:
    # Store q[i] = xmm2
    vmovsd  %xmm2, (%r8)

    # Advance pointers
    # Compute 8*m
    leaq    0(,%rdi,8), %rax        # rax = 8*m
    addq    %rax, %r12              # A pointer += 8*m
    addq    $8, %r10                # r pointer += 8
    addq    $8, %r8                 # q pointer += 8
    decq    %rsi                    # row count--

    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
