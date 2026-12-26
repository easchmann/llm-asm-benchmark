.code64
.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load arguments per System V AMD64 ABI
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th argument r at 8(%rsp)
    movq    8(%rsp), %r10            # r10 = r

    # Compute m_rounded = m & -4 (largest multiple of 4 <= m)
    movq    %rdi, %r11               # r11 = m
    andq    $-4, %r11                # r11 = m & ~3

    # Clear s[0..m-1] = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0      # xmm0 = 0.0
    xorq    %rax, %rax               # column index = 0
    testq   %r11, %r11
    jz      .clear_scalar
.clear_vector:
    vmovupd %ymm0, (%rcx, %rax, 8)   # store 4 zeros
    addq    $4, %rax
    cmpq    %rax, %r11
    jne     .clear_vector
.clear_scalar:
    cmpq    %rax, %rdi
    jge     .clear_done
    vmovsd  %xmm0, (%rcx, %rax, 8)   # store remaining zeros
    incq    %rax
    jmp     .clear_scalar
.clear_done:

    # Main loop over rows (n rows)
    testq   %rsi, %rsi
    jz      .end
.row_loop:
    # Initialize per-row registers
    vxorpd  %ymm2, %ymm2, %ymm2      # dot product accumulator = 0
    vbroadcastsd (%r10), %ymm3       # ymm3 = broadcast r[i]
    xorq    %rax, %rax               # column index j = 0

    # Vectorized part: process 4 columns at a time
    testq   %r11, %r11
    jz      .scalar_part
.vector_loop:
    vmovupd (%rdx, %rax, 8), %ymm0   # load A[i][j..j+3]
    vmovupd (%r9, %rax, 8), %ymm1    # load p[j..j+3]

    # Dot product: ymm2 += ymm0 * ymm1
    vmulpd  %ymm0, %ymm1, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # s update: s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm0, %ymm3, %ymm4
    vaddpd  (%rcx, %rax, 8), %ymm4, %ymm5
    vmovupd %ymm5, (%rcx, %rax, 8)

    addq    $4, %rax
    cmpq    %rax, %r11
    jne     .vector_loop

    # Reduce ymm2 (4 doubles) to scalar sum in xmm2
.scalar_part:
    vextractf128 $1, %ymm2, %xmm1    # high 128 bits
    vaddpd  %xmm1, %xmm2, %xmm2      # add low and high
    vhaddpd %xmm2, %xmm2, %xmm2      # horizontal add: xmm2[0] = sum of all 4

    # Scalar remainder loop (handles m % 4 != 0)
    cmpq    %rax, %rdi
    jge     .store_q
.scalar_loop:
    vmovsd  (%rdx, %rax, 8), %xmm0   # A[i][j]
    vmovsd  (%r9, %rax, 8), %xmm1    # p[j]

    # Dot product accumulation
    vmulsd  %xmm0, %xmm1, %xmm4      # A * p
    vaddsd  %xmm4, %xmm2, %xmm2      # sum += A*p

    # s update: s[j] += A[i][j] * r[i] (r[i] is in low 64 bits of xmm3)
    vmulsd  %xmm0, %xmm3, %xmm4      # A * r[i]
    vaddsd  (%rcx, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx, %rax, 8)

    incq    %rax
    cmpq    %rax, %rdi
    jl      .scalar_loop

    # Store q[i] = dot product
.store_q:
    vmovsd  %xmm2, (%r8)

    # Advance to next row
    addq    $8, %r10                 # r++
    addq    $8, %r8                  # q++
    leaq    (%rdx, %rdi, 8), %rdx    # A += m*8 (next row)
    decq    %rsi
    jnz     .row_loop

.end:
    vzeroupper
    ret

.size bicg, .-bicg
