.section .text
.globl mvt
.type mvt, @function
mvt:
    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    # Compute vector loop limit: %rax = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax               # %rax = n & ~3

    # %r10 = row index i
    xorq    %r10, %r10

outer_loop:
    cmpq    %r10, %rdi
    jge     done

    # Clear accumulator for dot product (x1)
    vxorpd  %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i] into %ymm3
    vbroadcastsd (%r8, %r10, 8), %ymm3

    # Vector loop over columns j = 0 .. %rax-1 step 4
    xorq    %r11, %r11              # j = 0

vector_loop:
    cmpq    %r11, %rax
    jge     vector_done

    # Load A[i][j..j+3] (row pointer %r9 + 8*j)
    vmovupd (%r9, %r11, 8), %ymm4

    # Load y_1[j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5

    # %ymm5 = A * y_1
    vmulpd  %ymm4, %ymm5, %ymm5

    # Accumulate dot product
    vaddpd  %ymm5, %ymm2, %ymm2

    # %ymm4 = A * y_2[i] (%ymm3 broadcast)
    vmulpd  %ymm3, %ymm4, %ymm4

    # Load x2[j..j+3], add, store
    vmovupd (%rdx, %r11, 8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx, %r11, 8)

    addq    $4, %r11
    jmp     vector_loop

vector_done:
    # Horizontal reduction of %ymm2 to scalar in %xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2      # sum in low 64 bits of %xmm2

    # Add to x1[i] (register first, then memory)
    vaddsd  (%rsi, %r10, 8), %xmm2, %xmm2   # %xmm2 += x1[i]
    vmovsd  %xmm2, (%rsi, %r10, 8)

    # Scalar loop for remaining columns j = %rax .. n-1
    movq    %rax, %r11
    # %xmm3 already holds y_2[i] (low 64 bits of %ymm3)
    vxorpd  %xmm0, %xmm0, %xmm0      # tail_sum = 0

scalar_loop:
    cmpq    %r11, %rdi
    jge     scalar_done

    # Load A[i][j]
    vmovsd  (%r9, %r11, 8), %xmm4
    # Load y_1[j]
    vmovsd  (%rcx, %r11, 8), %xmm5
    # tail_sum += A * y_1
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    # x2[j] += A * y_2[i]
    vmovsd  (%rdx, %r11, 8), %xmm5
    vmulsd  %xmm3, %xmm4, %xmm4      # %xmm4 = A * y_2[i]
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx, %r11, 8)

    incq    %r11
    jmp     scalar_loop

scalar_done:
    # Add tail_sum to x1[i] (register first, then memory)
    vaddsd  (%rsi, %r10, 8), %xmm0, %xmm0   # %xmm0 += x1[i]
    vmovsd  %xmm0, (%rsi, %r10, 8)

    # Advance row pointer by 8 * n bytes
    leaq    (%r9, %rdi, 8), %r9

    # Next row
    incq    %r10
    jmp     outer_loop

done:
    vzeroupper
    ret

.size mvt, .-mvt
