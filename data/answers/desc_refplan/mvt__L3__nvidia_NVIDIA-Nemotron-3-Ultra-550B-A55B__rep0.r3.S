.section .text
.globl mvt
.type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n & ~3 (largest multiple of 4 <= n)
    xorq    %r10, %r10             # i = 0
    testq   %rdi, %rdi
    jle     .Lend                  # if n <= 0 return (n>=1 per spec)

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Lend                  # if i >= n, done

    # Load y_2[i] into xmm5, then broadcast to ymm3 for vector loop
    vmovsd      (%r8, %r10, 8), %xmm5
    vbroadcastsd %xmm5, %ymm3

    # Clear ymm2 accumulator for dot product of row i with y_1
    vxorpd      %ymm2, %ymm2, %ymm2

    # Vectorized column loop: j = 0 .. rax-1 step 4
    xorq        %r11, %r11         # j = 0
    testq       %rax, %rax
    jz          .Lscalar_loop      # skip if rax == 0 (n < 4)

.Lvector_loop:
    # Load 4 elements of A[i][j..j+3]
    vmovupd     (%r9, %r11, 8), %ymm4
    # Load 4 elements of y_1[j..j+3]
    vmovupd     (%rcx, %r11, 8), %ymm5
    # ymm5 = y_1 * A
    vmulpd      %ymm4, %ymm5, %ymm5
    # Accumulate into ymm2
    vaddpd      %ymm5, %ymm2, %ymm2

    # Update x2: x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmovupd     (%rdx, %r11, 8), %ymm6   # load x2 segment
    vmulpd      %ymm3, %ymm4, %ymm4      # A * y_2[i] (ymm4 overwritten)
    vaddpd      %ymm4, %ymm6, %ymm6      # x2 + A*y_2[i]
    vmovupd     %ymm6, (%rdx, %r11, 8)   # store back

    addq        $4, %r11
    cmpq        %rax, %r11
    jl          .Lvector_loop

.Lscalar_loop:
    # Reduce ymm2 (4 lanes) to scalar in xmm2 (low 64 bits)
    vhaddpd     %ymm2, %ymm2, %ymm2          # [a+b, a+b, c+d, c+d]
    vextractf128 $1, %ymm2, %xmm3            # xmm3 = high 128 bits (c+d, c+d)
    vaddpd      %xmm3, %xmm2, %xmm2          # xmm2 = [a+b+c+d, a+b+c+d]
    # xmm2 now holds the vector part sum in its low 64 bits (high 64 bits also sum)

    # Reload y_2[i] for scalar tail (ymm3 still has broadcast, but we need scalar)
    vmovsd      (%r8, %r10, 8), %xmm5

    # Scalar tail: j = rax .. n-1
    cmpq        %rdi, %r11
    jge         .Lrow_end

.Lscalar_body:
    # Load A[i][j] and y_1[j]
    vmovsd      (%r9, %r11, 8), %xmm0
    vmovsd      (%rcx, %r11, 8), %xmm1
    vmulsd      %xmm1, %xmm0, %xmm0
    vaddsd      %xmm0, %xmm2, %xmm2          # accumulate dot product for x1

    # x2[j] += A[i][j] * y_2[i]
    vmovsd      (%r9, %r11, 8), %xmm0        # reload A[i][j]
    vmulsd      %xmm5, %xmm0, %xmm0          # A[i][j] * y_2[i]
    vaddsd      (%rdx, %r11, 8), %xmm0, %xmm0 # + x2[j]
    vmovsd      %xmm0, (%rdx, %r11, 8)       # store back

    incq        %r11
    cmpq        %rdi, %r11
    jl          .Lscalar_body

.Lrow_end:
    # x1[i] += accumulated dot product (xmm2)
    vaddsd      (%rsi, %r10, 8), %xmm2, %xmm2
    vmovsd      %xmm2, (%rsi, %r10, 8)

    # Advance row pointer: A += n * 8 bytes
    leaq        (%r9, %rdi, 8), %r9

    incq        %r10
    jmp         .Lrow_loop

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
