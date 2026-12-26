.section .text
.globl mvt
.type mvt, @function
.align 16
mvt:
    # Registers (System V AMD64 ABI):
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Caller-saved registers used: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # YMM registers used: ymm2, ymm3, ymm4, ymm5 (all caller-saved)

    mov     %rdi, %rax            # rax = n
    and     $-4, %rax             # rax = n & -4 (largest multiple of 4 <= n)
    xor     %r10, %r10            # r10 = i (row index) = 0

outer_loop:
    cmp     %rdi, %r10
    jge     done                  # if i >= n, exit

    # Clear accumulator for x1 dot product (4 lanes)
    vxorpd  %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8, %r10, 8), %ymm3

    # Vectorized column loop (step 4)
    xor     %r11, %r11            # r11 = j = 0
vector_loop:
    cmp     %rax, %r11
    jge     scalar_loop           # if j >= n&~3, go to scalar tail

    # Load A[i][j..j+3] (row-major)
    vmovupd (%r9, %r11, 8), %ymm4
    # Load y_1[j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5
    # ymm2 += A * y_1
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Update x2[j..j+3] += A * y_2[i]
    vmovupd (%rdx, %r11, 8), %ymm5      # load x2 segment
    vmulpd  %ymm3, %ymm4, %ymm4         # ymm4 = A * y_2[i]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx, %r11, 8)      # store back

    add     $4, %r11
    jmp     vector_loop

scalar_loop:
    # Reduce ymm2 (4 partial sums) to a scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # low 64 bits = total sum

    # Load y_2[i] as scalar for the tail
    vmovsd  (%r8, %r10, 8), %xmm3

    # Scalar tail: j from rax to n-1
    mov     %rax, %r11              # j = n & -4
scalar_loop_body:
    cmp     %rdi, %r11
    jge     scalar_done

    # Load A[i][j] and y_1[j]
    vmovsd  (%r9, %r11, 8), %xmm4
    vmovsd  (%rcx, %r11, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5     # xmm5 = A_ij * y_1_j
    vaddsd  %xmm5, %xmm2, %xmm2     # accumulate into x1 sum

    # x2[j] += A[i][j] * y_2[i]
    vmulsd  %xmm3, %xmm4, %xmm5     # xmm5 = A_ij * y_2_i
    vaddsd  (%rdx, %r11, 8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx, %r11, 8)

    inc     %r11
    jmp     scalar_loop_body

scalar_done:
    # Add accumulated sum to x1[i]
    vaddsd  (%rsi, %r10, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi, %r10, 8)

    # Advance row pointer: A += n * sizeof(double)
    lea     (%r9, %rdi, 8), %r9

    inc     %r10
    jmp     outer_loop

done:
    vzeroupper
    ret

.size mvt, .-mvt
