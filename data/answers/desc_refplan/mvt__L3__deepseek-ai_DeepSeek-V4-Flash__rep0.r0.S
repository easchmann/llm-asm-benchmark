    .text
    .globl mvt
mvt:
    # Save base pointer for stack alignment (though not strictly needed)
    pushq %rbp
    movq %rsp, %rbp

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    testq %rdi, %rdi
    jz .Ldone

    # Compute n & -4 (number of vector elements)
    movq %rdi, %rax
    andq $-4, %rax          # rax = n & -4 (multiple of 4, up to n)

    # Initialize row pointer
    # r9 already points to A[0][0], we'll keep it current

    # Outer loop: for i = 0 to n-1
    xorq %r10, %r10         # r10 = i (row index)

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    # ymm2 = 0 (dot product accumulator)
    vxorpd %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Vector part: j from 0 to rax-1, step 4
    xorq %r11, %r11         # r11 = j
    cmpq %rax, %r11
    jge .Lvector_done

.Lvector_loop:
    # Load A[i][j..j+3] - 4 doubles
    vmovupd (%r9,%r11,8), %ymm4

    # Load y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5

    # ymm2 += A * y_1
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Update x2[j..j+3] += A * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd %ymm4, %ymm3, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvector_loop

.Lvector_done:
    # Reduce ymm2 to a scalar sum
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2   # now xmm2 = sum of (0,1) + (2,3)
    vmovddup %xmm2, %xmm4        # xmm4 = [sum01, sum01]
    vaddpd %xmm4, %xmm2, %xmm2   # xmm2 = [sum, sum]
    vmovsd %xmm2, %xmm2, %xmm2   # extract low double
    # Now xmm2[0] = total sum

    # Scalar part: j from rax to n-1
    # Note: if rax == n, this loop is skipped
    cmpq %rdi, %rax
    jge .Lscalar_done

    # Convert sum in xmm2 to a scalar register for adding scalar contributions
    movsd %xmm2, %xmm0          # xmm0 will hold accumulated sum (scalar)
    movq %rax, %r11             # j = rax

.Lscalar_loop:
    # Load A[i][j]
    movsd (%r9,%r11,8), %xmm4
    # Load y_1[j]
    movsd (%rcx,%r11,8), %xmm5
    # sum += A * y_1
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0

    # Update x2[j] += A * y_2[i]
    movsd (%r9,%r11,8), %xmm6   # A again (reload to keep it simple)
    mulsd %xmm3, %xmm6          # A * y_2[i] (xmm3 has broadcast)
    addsd (%rdx,%r11,8), %xmm6  # + current x2[j]
    movsd %xmm6, (%rdx,%r11,8)

    incq %r11
    cmpq %rdi, %r11
    jl .Lscalar_loop

    # Add the final scalar sum to x1[i]
    # xmm0 has the total sum
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    jmp .Lrow_done

.Lscalar_done:
    # No scalar tail, just add the reduced sum to x1[i]
    # xmm2[0] has the sum
    addsd (%rsi,%r10,8), %xmm2
    movsd %xmm2, (%rsi,%r10,8)

.Lrow_done:
    # Advance row pointer by 8*n bytes
    leaq (%r9,%rdi,8), %r9

    # Increment i
    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbp
    ret
