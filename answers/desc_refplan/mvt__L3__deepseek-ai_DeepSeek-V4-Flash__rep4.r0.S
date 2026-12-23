    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Compute rax = n & -4  (largest multiple of 4 <= n)
    movq %rdi, %rax
    andq $-4, %rax          # rax = vector loop boundary (j step 4)

    xorl %r10d, %r10d       # i = 0
    testq %rdi, %rdi
    jle .Ldone              # if n <= 0 return (n is at least 1, but safe)

.Lrow_loop:
    # --- Broadcast y_2[i] into ymm3 ---
    vbroadcastsd (%r8, %r10, 8), %ymm3

    # --- Clear ymm2 for dot product accumulator ---
    vxorpd %ymm2, %ymm2, %ymm2

    # --- Vector section: handle j = 0 .. rax-1 in blocks of 4 ---
    xorl %r11d, %r11d       # j = 0
    cmpq %rax, %r11
    jge .Lvector_done

.Lvector_loop:
    # Load A[i][j..j+3] from row pointer (r9) + 8*j
    vmovupd (%r9, %r11, 8), %ymm4

    # ymm5 = y_1[j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5

    # ymm2 += A * y_1
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A * y_2[i]   (ymm3 is broadcast)
    vmulpd %ymm3, %ymm4, %ymm5
    vmovupd (%rdx, %r11, 8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx, %r11, 8)

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvector_loop

.Lvector_done:
    # --- Reduce ymm2 to scalar in xmm0 (sum of 4 lanes) ---
    vextractf128 $1, %ymm2, %xmm1
    vaddpd %xmm1, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = (s0+s1, s2+s3) -> sum in low double

    # --- Scalar tail: j = rax .. n-1 ---
    cmpq %rdi, %r11
    jge .Lscalar_done

.Lscalar_loop:
    # double a = A[i][j]
    movsd (%r9, %r11, 8), %xmm4

    # sum += a * y_1[j]
    movsd (%rcx, %r11, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0

    # x2[j] += a * y_2[i]
    movsd (%r8, %r10, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd (%rdx, %r11, 8), %xmm5
    movsd %xmm5, (%rdx, %r11, 8)

    incq %r11
    cmpq %rdi, %r11
    jl .Lscalar_loop

.Lscalar_done:
    # x1[i] += sum
    addsd (%rsi, %r10, 8), %xmm0
    movsd %xmm0, (%rsi, %r10, 8)

    # Advance row pointer by 8*n bytes
    leaq (%r9, %rdi, 8), %r9

    # next row
    incq %r10
    cmpq %rdi, %r10
    jl .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size mvt, .-mvt
