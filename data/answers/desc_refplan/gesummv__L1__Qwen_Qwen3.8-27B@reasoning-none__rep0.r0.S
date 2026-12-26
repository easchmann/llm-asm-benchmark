.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Arguments:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    # xmm0 = alpha
    # xmm1 = beta

    testq %rdi, %rdi
    jz .Lret

    # Compute 8*n for row stride
    movq %rdi, %r11
    shlq $3, %r11

    # n & -4 (floor to multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax

    # Save the original A, B pointers
    movq %rsi, %r12    # A start
    movq %rdx, %r13    # B start

    # Row loop
    # r10 = current row index (0 to n-1)
    xorl %r10d, %r10d

.Lrow_loop:
    # Current row pointers
    # A_row = r12 + r10 * (8*n)  -- but let's just use the running pointers
    # Actually, let's use r12 as current A row, r13 as current B row
    # We'll advance them each iteration

    # Clear accumulators
    vpxor %ymm2, %ymm2, %ymm2   # A sum accumulator
    vpxor %ymm3, %ymm3, %ymm3   # B sum accumulator

    # Vector part: process 4 doubles at a time
    # j from 0 to n&-4 - 1, step 4
    movq %rax, %r14             # number of elements to process in vector part
    xorl %r15d, %r15d           # j index

.Lvec_loop:
    testq %r14, %r14
    jz .Lvec_done

    # Load x[j..j+3]
    # x pointer is r8, offset = r15 * 8
    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %rax              # rax = r15 * 8 * 2 = r15 * 16
    vmovupd 0(,%rax,1), %ymm4    # Actually need x + 8*r15
    # Let me redo: x + 8*r15
    leaq 0(,%r15,8), %rax        # rax = 8*r15
    vmovupd 0(%r8,%rax,1), %ymm4 # load x[j..j+3]

    # Load A row elements and multiply
    # A_row = r12, offset = 8*r15
    vmovupd 0(%r12,%rax,1), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Load B row elements and multiply
    vmovupd 0(%r13,%rax,1), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addl $4, %r15d
    subq $4, %r14
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm2 (A sum) to scalar
    # ymm2 has [a0, a1, a2, a3]
    # Sum: (a0+a2) + (a1+a3)
    # Extract upper 128 bits
    vpermilps $0x39, %ymm2, %ymm5   # Not quite right for doubles
    # For doubles: swap lanes of 128-bit
    vextracti128 $1, %ymm2, %xmm5
    vunpcklpd %xmm0, %xmm0, %xmm0   # dummy
    # Better approach:
    # ymm2 = [d0, d1, d2, d3]
    # Upper 128: [d2, d3]
    # Add lower 128 [d0, d1] + upper 128 [d2, d3] = [d0+d2, d1+d3]
    vextracti128 $1, %ymm2, %xmm5
    vextracti128 $0, %ymm2, %xmm6
    vaddpd %xmm5, %xmm6, %xmm6     # [d0+d2, d1+d3]
    # Now sum the two: (d0+d2) + (d1+d3)
    vshufpd $0x1, %xmm6, %xmm6, %xmm7  # swap: [d1+d3, d0+d2]
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd 0(%rsp), %xmm0          # dummy to satisfy... no wait, xmm0 is alpha!
    
    # Oops, I can't use xmm0. Let me use different temp registers.
    # Let me restart the reduction with proper register usage.
    #
    # I need: xmm6 = A_sum (scalar in lower 64 bits of xmm6 or similar)
    # Let me redo this section.

    # Actually let me just rewrite with clearer register usage.
    # I'll use:
    # ymm2 = A vector accumulator
    # ymm3 = B vector accumulator
    # ymm4, ymm5 = temps for loads
    # xmm6, xmm7 = temps for reduction
    # Then move result to ymm6 (or just use xmm6) for the scalar computation

    # Let me redo from .Lvec_done

.Lreduce:
    # Reduce A sum (ymm2) to scalar
    vextracti128 $1, %ymm2, %xmm5
    vextracti128 $0, %ymm2, %xmm6
    vaddpd %xmm5, %xmm6, %xmm6     # xmm6 = [d0+d2, d1+d3]
    vshufpd $0x1, %xmm6, %xmm6, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovapd %xmm6, %xmm6           # A_sum is in xmm6[63:0]

    # Reduce B sum (ymm3) to scalar
    vextracti128 $1, %ymm3, %xmm5
    vextracti128 $0, %ymm3, %xmm7
    vaddpd %xmm5, %xmm7, %xmm7     # xmm7 = [e0+e2, e1+e3]
    vshufpd $0x1, %xmm7, %xmm7, %xmm5
    vaddpd %xmm5, %xmm7, %xmm7
    vmovapd %xmm7, %xmm7           # B_sum is in xmm7[63:0]

    # Scalar tail: process remaining n%4 elements
    # j goes from (n & -4) to n-1
    movq %rdi, %r14
    subq %rax, %r14                # r14 = n - (n&-4) = n%4
    movq %rax, %r15                # r15 = n&-4, starting index for tail
    # Current column offset in bytes: 8 * r15
    movq %r15, %rax
    shlq $3, %rax

.Lscalar_tail:
    testq %r14, %r14
    jz .Ltail_done

    # Load A[r15]
    movq %r15, %rax
    shlq $3, %rax
    vmovsd 0(%r12,%rax,1), %xmm5   # A[i][j]
    vmulsd 0(%r8,%rax,1), %xmm5, %xmm5  # A[i][j]*x[j]
    vaddsd %xmm5, %xmm6, %xmm6     # A_sum += A[i][j]*x[j]

    # Load B[r15]
    vmovsd 0(%r13,%rax,1), %xmm5   # B[i][j]
    vmulsd 0(%r8,%rax,1), %xmm5, %xmm5  # B[i][j]*x[j]
    vaddsd %xmm5, %xmm7, %xmm7     # B_sum += B[i][j]*x[j]

    addq $1, %r15
    subq $1, %r14
    jmp .Lscalar_tail

.Ltail_done:
    # Now xmm6 = A_sum, xmm7 = B_sum
    # Store tmp[i] = A_sum
    movq %r10, %rax
    shlq $3, %rax
    vmovsd %xmm6, 0(%rcx,%rax,1)

    # y[i] = alpha * A_sum + beta * B_sum
    # alpha is in xmm0, beta is in xmm1
    vmulsd %xmm6, %xmm0, %xmm5     # alpha * A_sum
    vmulsd %xmm7, %xmm1, %xmm5     # Wait, this overwrites. Need two temps.
    
    # Let me use ymm4, ymm5 for this
    vmulsd %xmm6, %xmm0, %xmm5     # alpha * A_sum in xmm5
    vmulsd %xmm7, %xmm1, %xmm4     # beta * B_sum in xmm4
    vaddsd %xmm4, %xmm5, %xmm5     # result in xmm5

    vmovsd %xmm5, 0(%r9,%rax,1)    # store y[i]

    # Advance to next row
    addl $1, %r10d
    cmpq %r10, %rdi
    jae .Lrow_loop_done

    addq %r11, %r12                # A row pointer += 8*n
    addq %r11, %r13                # B row pointer += 8*n
    jmp .Lrow_loop

.Lrow_loop_done:
    vzeroupper
    ret

.Lret:
    vzeroupper
    ret

.size gesummv, .-gesummv
