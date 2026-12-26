    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Check if n is zero
    testq   %rdi, %rdi
    je      .Lend

    # r12 = n (we'll use r12 as a general purpose reg, but r12 is callee-saved)
    # Let's just use r10, r11, rax, rbx, etc. and save what we need.
    # Actually, let me re-examine the plan. The plan says:
    # - rsi and rdx are used as the pointers to the current rows of A and B and advance by 8*n bytes per row.
    # - r10 is the row index i, r11 the column index j, rax = n & -4.
    # - ymm2 and ymm3 accumulate the partial sums for A and B; ymm4, ymm5 temporaries. xmm0 and xmm1 are kept unchanged.
    # - Only caller-saved registers are used; nothing is saved.

    # Wait, but we need alpha and beta throughout the loop. Let me save them in ymm registers.
    # The plan says "xmm0 and xmm1 are kept unchanged" - but we can't keep them unchanged if we use them for loading data.
    # Let me re-read: "xmm0 and xmm1 are kept unchanged" probably means we don't overwrite the alpha/beta values.
    # But we use xmm0 and xmm1 for loads in the original code. Let me use ymm4 for alpha and ymm5 for beta.

    # Actually, let me just follow the plan more carefully.
    # Plan:
    # - rsi and rdx point to current rows of A and B, advance by 8*n per row.
    # - r10 = row index i, r11 = column index j, rax = n & -4
    # - ymm2, ymm3 = accumulators, ymm4, ymm5 = temporaries
    # - xmm0 = alpha, xmm1 = beta (kept unchanged)

    # Let me save alpha and beta first
    vmovsd  %xmm0, %xmm4        # xmm4 = alpha (using 128-bit form)
    vmovsd  %xmm1, %xmm5        # xmm5 = beta

    # r10 = row index i, starting at 0
    movq    $0, %r10

    # Compute n & -4 for vector loop bound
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
    # Load x[j..j+3], A[i][j..j+3], B[i][j..j+3]
    vmovupd (%r8, %r11, 8), %ymm0      # ymm0 = x[j..j+3]
    vmovupd (%rsi, %r11, 8), %ymm1     # ymm1 = A[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2        # ymm2 += ymm1

    vmovupd (%rdx, %r11, 8), %ymm1     # ymm1 = B[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm3, %ymm3        # ymm3 += ymm1

    addq    $4, %r11
    cmpq    %r11, %rax
    jl      .Lvec_loop

.Lscalar_part:
    # Handle remaining columns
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
    movsd   %xmm2, (%rcx, %r10, 8)

    # y[i] = alpha * dot(A_row, x) + beta * dot(B_row, x)
    # alpha = xmm4, beta = xmm5
    movsd   %xmm2, %xmm0               # xmm0 = A_dot
    mulsd   %xmm4, %xmm0               # xmm0 = alpha * A_dot
    movsd   %xmm3, %xmm1               # xmm1 = B_dot
    mulsd   %xmm5, %xmm1               # xmm1 = beta * B_dot
    addsd   %xmm1, %xmm0               # xmm0 = alpha * A_dot + beta * B_dot
    movsd   %xmm0, (%r9, %r10, 8)      # y[i] = result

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
