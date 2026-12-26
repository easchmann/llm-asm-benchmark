.section .text
.globl mvt
.type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov     rax, rdi
    and     rax, -4              # rax = n & ~3 (largest multiple of 4 <= n)
    xor     r10, r10             # i = 0
    test    rdi, rdi
    jle     .Lend                # if n <= 0 return (n>=1 per spec)

.Lrow_loop:
    cmp     r10, rdi
    jge     .Lend                # if i >= n, done

    # Broadcast y_2[i] into ymm3, keep scalar copy in xmm5
    vbroadcastsd ymm3, [r8 + r10*8]
    vmovsd      xmm5, xmm3       # xmm5 = y_2[i] for scalar tail

    # Clear ymm2 accumulator for dot product of row i with y_1
    vxorpd      ymm2, ymm2, ymm2

    # Vectorized column loop: j = 0 .. rax-1 step 4
    xor         r11, r11         # j = 0
    test        rax, rax
    jz          .Lscalar_loop    # skip if rax == 0 (n < 4)

.Lvector_loop:
    # Load 4 elements of A[i][j..j+3]
    vmovupd     ymm4, [r9 + r11*8]
    # Load 4 elements of y_1[j..j+3]
    vmovupd     ymm5, [rcx + r11*8]
    # ymm5 = y_1 * A
    vmulpd      ymm5, ymm5, ymm4
    # Accumulate into ymm2
    vaddpd      ymm2, ymm2, ymm5

    # Update x2: x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmovupd     ymm5, [rdx + r11*8]   # load x2 segment
    vmulpd      ymm4, ymm4, ymm3      # A * y_2[i]
    vaddpd      ymm5, ymm5, ymm4      # x2 + A*y_2[i]
    vmovupd     [rdx + r11*8], ymm5   # store back

    add         r11, 4
    cmp         r11, rax
    jl          .Lvector_loop

.Lscalar_loop:
    # Reduce ymm2 (4 lanes) to scalar in xmm6
    vhaddpd     ymm2, ymm2, ymm2          # [a+b, a+b, c+d, c+d]
    vextractf128 xmm3, ymm2, 1            # xmm3 = high 128 bits (c+d, c+d)
    vaddpd      xmm2, xmm2, xmm3          # xmm2 = [a+b+c+d, a+b+c+d]
    vhaddpd     xmm2, xmm2, xmm2          # xmm2 = [sum, sum]
    vmovsd      xmm6, xmm2                # xmm6 = sum of vector part

    # Scalar tail: j = rax .. n-1
    cmp         r11, rdi
    jge         .Lrow_end

.Lscalar_body:
    # Load A[i][j] and y_1[j]
    vmovsd      xmm0, [r9 + r11*8]
    vmovsd      xmm1, [rcx + r11*8]
    vmulsd      xmm0, xmm0, xmm1
    vaddsd      xmm6, xmm6, xmm0          # accumulate dot product for x1

    # x2[j] += A[i][j] * y_2[i]
    vmovsd      xmm0, [r9 + r11*8]        # reload A[i][j]
    vmulsd      xmm0, xmm0, xmm5          # A[i][j] * y_2[i]
    vaddsd      xmm0, xmm0, [rdx + r11*8] # + x2[j]
    vmovsd      [rdx + r11*8], xmm0       # store back

    inc         r11
    cmp         r11, rdi
    jl          .Lscalar_body

.Lrow_end:
    # x1[i] += accumulated dot product (xmm6)
    vaddsd      xmm6, xmm6, [rsi + r10*8]
    vmovsd      [rsi + r10*8], xmm6

    # Advance row pointer: A += n * 8 bytes
    lea         r9, [r9 + rdi*8]

    inc         r10
    jmp         .Lrow_loop

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
