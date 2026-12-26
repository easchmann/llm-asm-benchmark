    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Preserve alpha and beta in xmm4 and xmm5
    movsd   %xmm0, %xmm4        # xmm4 = alpha
    movsd   %xmm1, %xmm5        # xmm5 = beta

    # Row index
    movq    $0, %r10

    # Vector loop bound: rax = n & ~3
    movq    %rdi, %rax
    andq    $-4, %rax

.Lrow_loop:
    # Clear accumulators for this row
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Column index
    movq    $0, %r11

    # Vector part: process 4 doubles at a time
    cmpq    %r11, %rax
    jge     .Lscalar_part

.Lvec_loop:
    # Load x[j..j+3]
    vmovupd (%r8, %r11, 8), %ymm4     # ymm4 = x[j..j+3]

    # A row contribution
    vmovupd (%rsi, %r11, 8), %ymm5    # ymm5 = A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5       # ymm5 = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2       # ymm2 += ymm5

    # B row contribution
    vmovupd (%rdx, %r11, 8), %ymm5    # ymm5 = B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5       # ymm5 = B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm3, %ymm3       # ymm3 += ymm5

    addq    $4, %r11
    cmpq    %r11, %rax
    jl      .Lvec_loop

.Lscalar_part:
    # Handle remaining columns
    cmpq    %r11, %rdi
    jge     .Lreduce

.Lscalar_loop:
    # A[i][j] * x[j]
    movsd   (%r8, %r11, 8), %xmm0     # xmm0 = x[j]
    movsd   (%rsi, %r11, 8), %xmm1    # xmm1 = A[i][j]
    mulsd   %xmm0, %xmm1              # xmm1 = A[i][j] * x[j]
    addsd   %xmm1, %xmm2              # xmm2 += A[i][j] * x[j]

    # B[i][j] * x[j]
    movsd   (%rdx, %r11, 8), %xmm1    # xmm1 = B[i][j]
    mulsd   %xmm0, %xmm1              # xmm1 = B[i][j] * x[j]
    addsd   %xmm1, %xmm3              # xmm3 += B[i][j] * x[j]

    addq    $1, %r11
    cmpq    %r11, %rdi
    jl      .Lscalar_loop

.Lreduce:
    # Reduce ymm2 (4 doubles) to scalar in lower lane of xmm2
    vextractf128 $1, %ymm2, %xmm0     # xmm0 = upper 2 doubles
    addpd   %xmm0, %xmm2              # xmm2 = [s0+s2, s1+s3]
    unpckhpd %xmm2, %xmm2             # xmm2 = [s1+s3, s1+s3]
    addsd   %xmm2, %xmm2              # xmm2 lower = s0+s2+s1+s3

    # Reduce ymm3 (4 doubles) to scalar in lower lane of xmm3
    vextractf128 $1, %ymm3, %xmm0     # xmm0 = upper 2 doubles
    addpd   %xmm0, %xmm3              # xmm3 = [t0+t2, t1+t3]
    unpckhpd %xmm3, %xmm3             # xmm3 = [t1+t3, t1+t3]
    addsd   %xmm3, %xmm3              # xmm3 lower = t0+t2+t1+t3

    # Store results
    # tmp[i] = dot(A_row, x)
    movsd   %xmm2, (%rcx, %r10, 8)

    # y[i] = alpha * dot(A_row, x) + beta * dot(B_row, x)
    mulsd   %xmm4, %xmm2              # xmm2 = alpha * A_dot
    mulsd   %xmm5, %xmm3              # xmm3 = beta * B_dot
    addsd   %xmm3, %xmm2              # xmm2 = alpha * A_dot + beta * B_dot
    movsd   %xmm2, (%r9, %r10, 8)

    # Advance to next row
    addq    $1, %r10
    cmpq    %r10, %rdi
    je      .Ldone

    # Advance row pointers by 8*n bytes
    leaq    0(,%rdi,8), %rax
    addq    %rax, %rsi
    addq    %rax, %rdx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
