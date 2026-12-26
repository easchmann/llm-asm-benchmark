    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Check if n is zero (not strictly needed per spec n >= 1, but safe)
    testq   %rdi, %rdi
    je      .Lend

    # Save alpha and beta to ymm registers to keep xmm0/xmm1 free for other uses
    # Note: vmovsd with ymm destination broadcasts the value to both 128-bit lanes.
    # However, we only need the lower 64 bits for scalar arithmetic, so this is safe.
    # Actually, let's use xmm registers for alpha/beta to be safe and simple, 
    # and avoid overwriting them in the main loop.
    # Let's store alpha in xmm4 and beta in xmm5.
    movsd   %xmm0, %xmm4        # xmm4 = alpha
    movsd   %xmm1, %xmm5        # xmm5 = beta

    # r10 = row index i
    movq    $0, %r10

    # rax = n & -4 (vector loop bound)
    movq    %rdi, %rax
    andq    $-4, %rax

.Lrow_loop:
    # Clear accumulators
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3

    # Column index j
    movq    $0, %r11

    # Vector part: process 4 doubles at a time
    cmpq    %r11, %rax
    jge     .Lscalar_part

.Lvec_loop:
    # Load x[j..j+3]
    vmovupd (%r8, %r11, 8), %ymm0      # ymm0 = x[j..j+3]

    # Load A[i][j..j+3], multiply, add to accumulator
    vmovupd (%rsi, %r11, 8), %ymm1     # ymm1 = A[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2        # ymm2 += ymm1

    # Load B[i][j..j+3], multiply, add to accumulator
    vmovupd (%rdx, %r11, 8), %ymm1     # ymm1 = B[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm3, %ymm3        # ymm3 += ymm1

    addq    $4, %r11
    cmpq    %r11, %rax
    jl      .Lvec_loop

.Lscalar_part:
    # Handle remaining columns (if n % 4 != 0)
    cmpq    %r11, %rdi
    jge     .Lreduce

.Lscalar_loop:
    # A[i][j] * x[j]
    movsd   (%r8, %r11, 8), %xmm0      # xmm0 = x[j]
    movsd   (%rsi, %r11, 8), %xmm1     # xmm1 = A[i][j]
    mulsd   %xmm0, %xmm1               # xmm1 = A[i][j] * x[j]
    addsd   %xmm1, %xmm2               # xmm2 += A[i][j] * x[j]

    # B[i][j] * x[j]
    movsd   (%rdx, %r11, 8), %xmm1     # xmm1 = B[i][j]
    mulsd   %xmm0, %xmm1               # xmm1 = B[i][j] * x[j]
    addsd   %xmm1, %xmm3               # xmm3 += B[i][j] * x[j]

    addq    $1, %r11
    cmpq    %r11, %rdi
    jl      .Lscalar_loop

.Lreduce:
    # Reduce ymm2 to scalar in xmm2
    # ymm2 contains [s0, s1, s2, s3]
    vextractf128 $1, %ymm2, %xmm0      # xmm0 = [s2, s3]
    addpd   %xmm0, %xmm2               # xmm2 = [s0+s2, s1+s3]
    movhlps %xmm2, %xmm0               # xmm0 = [s1+s3, s1+s3]
    addpd   %xmm0, %xmm2               # xmm2 = [s0+s2+s1+s3, s1+s3+s1+s3] -> lower is sum

    # Reduce ymm3 to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm0      # xmm0 = [t2, t3]
    addpd   %xmm0, %xmm3               # xmm3 = [t0+t2, t1+t3]
    movhlps %xmm3, %xmm0               # xmm0 = [t1+t3, t1+t3]
    addpd   %xmm0, %xmm3               # xmm3 = [t0+t2+t1+t3, t1+t3+t1+t3] -> lower is sum

    # Now xmm2 = dot(A_row, x), xmm3 = dot(B_row, x)
    # tmp[i] = dot(A_row, x)
    movsd   %xmm2, (%rcx, %r10, 8)

    # y[i] = alpha * dot(A_row, x) + beta * dot(B_row, x)
    # alpha = xmm4, beta = xmm5
    mulsd   %xmm4, %xmm2               # xmm2 = alpha * A_dot
    mulsd   %xmm5, %xmm3               # xmm3 = beta * B_dot
    addsd   %xmm3, %xmm2               # xmm2 = alpha * A_dot + beta * B_dot
    movsd   %xmm2, (%r9, %r10, 8)      # y[i] = result

    # Advance to next row
    addq    $1, %r10
    cmpq    %r10, %rdi
    je      .Ldone

    # Advance row pointers by 8*n
    leaq    0(,%rdi,8), %rax
    addq    %rax, %rsi
    addq    %rax, %rdx
    jmp     .Lrow_loop

.Ldone:
.Lend:
    vzeroupper
    ret

    .size gesummv, .-gesummv
