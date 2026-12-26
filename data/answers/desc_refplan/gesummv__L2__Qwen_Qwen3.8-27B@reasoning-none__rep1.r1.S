    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Check if n is zero
    testq   %rdi, %rdi
    je      .Lend

    # Save n and pointers
    movq    %rdi, %r12          # r12 = n (callee-saved, we must preserve it)
    # We'll use r13 as the row index, but must save/restore it

    # Save alpha and beta in ymm registers (keep them for the final computation)
    vmovsd  %xmm0, %xmm4        # xmm4 = alpha
    vmovsd  %xmm1, %xmm5        # xmm5 = beta

    # We'll use r10 for column index j, r11 for row index i
    # Actually, let me use a different approach to avoid callee-saved registers
    # We'll use only caller-saved registers except we need to save r12 and r13

    # Save r12 and r13 on stack
    pushq   %r12
    pushq   %r13

    movq    $0, %r12            # r12 = n (local, will be restored)
    movq    %rdi, %r11          # r11 = n (row count)
    movq    $0, %r12            # r12 = row index i

.Lrow_loop:
    # Accumulators for dot products: ymm2 = A_dot, ymm3 = B_dot
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3

    # Column counter
    movq    $0, %r10

    # Vector part: process 4 doubles at a time
    # Compute n & -4 for vector loop bound
    movq    %r11, %rax
    andq    $-4, %rax
    movq    %rax, %r13          # r13 = n & -4

    cmpq    %r13, %r10
    jge     .Lscalar_part

.Lvec_loop:
    # Load x[j..j+3], A[i][j..j+3], B[i][j..j+3]
    vmovupd (%r8, %r10, 8), %ymm0      # ymm0 = x[j..j+3]
    vmovupd (%rsi, %r10, 8), %ymm1     # ymm1 = A[i][j..j+3]
    
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2        # ymm2 += A[i][j..j+3] * x[j..j+3]

    vmovupd (%rdx, %r10, 8), %ymm1     # ymm1 = B[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm3, %ymm3        # ymm3 += B[i][j..j+3] * x[j..j+3]

    addq    $4, %r10
    cmpq    %r13, %r10
    jl      .Lvec_loop

.Lscalar_part:
    # Handle remaining columns
    cmpq    %r11, %r10
    jge     .Lreduce

.Lscalar_loop:
    # A[i][j] * x[j]
    movsd   (%r8, %r10, 8), %xmm0      # xmm0 = x[j]
    movsd   (%rsi, %r10, 8), %xmm1     # xmm1 = A[i][j]
    mulsd   %xmm0, %xmm1               # xmm1 = A[i][j] * x[j]
    addsd   %xmm1, %xmm2               # xmm2 += A[i][j] * x[j]

    # B[i][j] * x[j]
    movsd   (%rdx, %r10, 8), %xmm1     # xmm1 = B[i][j]
    mulsd   %xmm0, %xmm1               # xmm1 = B[i][j] * x[j]
    addsd   %xmm1, %xmm3               # xmm3 += B[i][j] * x[j]

    addq    $1, %r10
    cmpq    %r11, %r10
    jl      .Lscalar_loop

.Lreduce:
    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm0      # xmm0 = upper half of ymm2
    addpd   %xmm0, %xmm2               # xmm2 = lower + upper
    movhlps %xmm2, %xmm0               # xmm0 = xmm2[1]
    addpd   %xmm0, %xmm2               # xmm2 = sum of all 4

    # Reduce ymm3 to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm0      # xmm0 = upper half of ymm3
    addpd   %xmm0, %xmm3               # xmm3 = lower + upper
    movhlps %xmm3, %xmm0               # xmm0 = xmm3[1]
    addpd   %xmm0, %xmm3               # xmm3 = sum of all 4

    # Now xmm2 = dot(A_row, x), xmm3 = dot(B_row, x)
    # tmp[i] = dot(A_row, x)
    movsd   %xmm2, (%rcx, %r12, 8)

    # y[i] = alpha * dot(A_row, x) + beta * dot(B_row, x)
    # alpha = xmm4, beta = xmm5
    movsd   %xmm2, %xmm0               # xmm0 = A_dot
    mulsd   %xmm4, %xmm0               # xmm0 = alpha * A_dot
    movsd   %xmm3, %xmm1               # xmm1 = B_dot
    mulsd   %xmm5, %xmm1               # xmm1 = beta * B_dot
    addsd   %xmm1, %xmm0               # xmm0 = alpha * A_dot + beta * B_dot
    movsd   %xmm0, (%r9, %r12, 8)      # y[i] = result

    # Advance to next row
    addq    $1, %r12
    cmpq    %r11, %r12
    je      .Ldone

    # Advance row pointers by 8*n
    leaq    0(,%r11,8), %rax
    addq    %rax, %rsi
    addq    %rax, %rdx
    jmp     .Lrow_loop

.Ldone:
.Lend:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12

    vzeroupper
    ret

    .size gesummv, .-gesummv
