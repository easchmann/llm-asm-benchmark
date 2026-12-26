.file "mvt.S"
.text
.globl mvt
.type mvt, @function
mvt:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A (row pointer)
    # r10 = i (row index)
    # r11 = j (column index)
    # rax = n & -4

    mov     %rdi, %rax
    and     $-4, %rax          # rax = n & -4 (multiple of 4)
    xor     %r10, %r10         # i = 0
    test    %rdi, %rdi
    jle     .Lend              # n <= 0 (n>=1 per spec, but safe)

.Louter:
    # Clear ymm2 accumulator for dot product
    vxorpd  %ymm2, %ymm2, %ymm2
    # Broadcast y_2[i] into ymm3
    vmovq   0(%r8, %r10, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    # Save y_2[i] scalar in xmm6 (not clobbered by vector loop)
    vmovq   %xmm3, %xmm6

    # Vector inner loop (4 doubles per iteration)
    xor     %r11, %r11         # j = 0
    cmp     %rax, %r11
    jge     .Lscalar_tail

.Lvector:
    # Load A[i][j..j+3] -> ymm4
    vmovupd (%r9, %r11, 8), %ymm4
    # Load y_1[j..j+3] -> ymm5
    vmovupd (%rcx, %r11, 8), %ymm5
    # ymm5 = A * y_1
    vmulpd  %ymm5, %ymm4, %ymm5
    # Accumulate into ymm2
    vaddpd  %ymm5, %ymm2, %ymm2

    # Load x2[j..j+3] -> ymm5
    vmovupd (%rdx, %r11, 8), %ymm5
    # ymm4 = A * y_2[i] (ymm3 holds broadcast y_2[i])
    vmulpd  %ymm3, %ymm4, %ymm4
    # ymm5 += ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    # Store x2[j..j+3]
    vmovupd %ymm5, (%rdx, %r11, 8)

    add     $4, %r11
    cmp     %rax, %r11
    jl      .Lvector

.Lscalar_tail:
    # Reduce ymm2 to scalar in xmm2 (low 64 bits)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[0] = sum of four lanes

    # Scalar loop for remaining columns (j from rax to n-1)
    mov     %rax, %r11
    cmp     %rdi, %r11
    jge     .Ladd_x1

.Lscalar:
    # Load A[i][j]
    vmovq   (%r9, %r11, 8), %xmm3
    # Load y_1[j]
    vmovq   (%rcx, %r11, 8), %xmm5
    # xmm5 = Aij * y_1[j]
    vmulsd  %xmm5, %xmm3, %xmm5
    # Accumulate dot product
    vaddsd  %xmm5, %xmm2, %xmm2

    # Load x2[j]
    vmovq   (%rdx, %r11, 8), %xmm5
    # xmm3 = Aij * y_2[i] (xmm6 holds y_2[i])
    vmulsd  %xmm6, %xmm3, %xmm3
    # x2[j] += Aij * y_2[i]
    vaddsd  %xmm3, %xmm5, %xmm5
    # Store x2[j]
    vmovq   %xmm5, (%rdx, %r11, 8)

    add     $1, %r11
    cmp     %rdi, %r11
    jl      .Lscalar

.Ladd_x1:
    # Add accumulated dot product to x1[i]
    vmovq   (%rsi, %r10, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovq   %xmm3, (%rsi, %r10, 8)

    # Advance to next row: row pointer += 8 * n
    lea     (%r9, %rdi, 8), %r9
    inc     %r10
    cmp     %rdi, %r10
    jl      .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
