    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Arguments: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta

    test    rdi, rdi
    jle     .Lret

    mov     r14, rdi              # r14 = n
    mov     r15, rdi              # r15 = n_aligned
    and     r15, -4               # r15 = n & ~3

    mov     r10, rdi              # r10 = n
    shl     r10, 3                 # r10 = row stride = n*8

    # rsi = A (row 0 pointer)
    # rdx = B (row 0 pointer)
    # rcx = tmp
    # r8  = x
    # r9  = y

    xor     r12, r12              # r12 = i = 0

.Louter:
    # rsi points to A[i][0], rdx points to B[i][0]
    vpxor   ymm2, ymm2, ymm2     # accumulator for A part
    vpxor   ymm3, ymm3, ymm3     # accumulator for B part

    xor     r13, r13              # r13 = j = 0

    cmp     r13, r15
    jae     .Lscalar

.Lvector:
    mov     rax, r13
    shl     rax, 3                 # rax = j*8

    vmovupd ymm4, [r8 + rax]     # load x[j..j+3]
    vmulpd  ymm5, ymm4, [rsi + rax]  # A[i][j..j+3] * x[j..j+3]
    vaddpd  ymm2, ymm2, ymm5
    vmulpd  ymm5, ymm4, [rdx + rax]  # B[i][j..j+3] * x[j..j+3]
    vaddpd  ymm3, ymm3, ymm5

    add     r13, 4
    cmp     r13, r15
    jl      .Lvector

.Lscalar:
    cmp     r13, r14
    jge     .Lreduce

.Lscalar_loop:
    mov     rax, r13
    shl     rax, 3                 # rax = j*8

    vmovsd  xmm4, [rsi + rax]     # A[i][j]
    vmovsd  xmm5, [r8 + rax]     # x[j]
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm2, xmm2, xmm4

    vmovsd  xmm4, [rdx + rax]     # B[i][j]
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm3, xmm3, xmm4

    inc     r13
    cmp     r13, r14
    jl      .Lscalar_loop

.Lreduce:
    # Reduce ymm2 to scalar in xmm2
    # After scalar loop, xmm2 has the sum in lane 0, upper lanes have partial sums from vector part
    # We need to combine all four lanes

    # For ymm2: lane0 (scalar part + first vector partial), lane1 (second vector partial),
    # lane2 (third vector partial), lane3 (fourth vector partial)
    # Actually, vaddsd with xmm source only modifies the corresponding lane in ymm destination.
    # So after scalar loop, xmm2[0] has scalar additions, and ymm2[1], ymm2[2], ymm2[3] have vector partials.

    vextractf128 xmm4, ymm2, 1   # upper 128 bits: [a1, a3]
    vextractf128 xmm5, ymm2, 0   # lower 128 bits: [a0, a2]
    vaddpd   xmm4, xmm4, xmm5   # xmm4 = [a0+a1, a2+a3]
    movaps   xmm5, xmm4
    psrlq    xmm5, 32            # xmm5 = [a2+a3, 0]
    vaddpd   xmm4, xmm4, xmm5   # xmm4 = [total, total]
    vextractf128 xmm2, xmm4, 0   # xmm2 = total A sum

    # For ymm3: same reduction
    vextractf128 xmm4, ymm3, 1
    vextractf128 xmm5, ymm3, 0
    vaddpd   xmm4, xmm4, xmm5
    movaps   xmm5, xmm4
    psrlq    xmm5, 32
    vaddpd   xmm4, xmm4, xmm5
    vextractf128 xmm3, xmm4, 0   # xmm3 = total B sum

    # Store tmp[i] = A_sum
    mov     rax, r12
    shl     rax, 3                 # rax = i*8
    vmovsd  [rcx + rax], xmm2

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd  xmm4, xmm2, xmm0      # alpha * A_sum
    vmulsd  xmm5, xmm3, xmm1      # beta * B_sum
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9 + rax], xmm4

    # Advance to next row
    add     rsi, r10
    add     rdx, r10
    inc     r12
    cmp     r12, r14
    jl      .Louter

.Lret:
    vzeroupper
    ret

    .size gesummv, .-gesummv
