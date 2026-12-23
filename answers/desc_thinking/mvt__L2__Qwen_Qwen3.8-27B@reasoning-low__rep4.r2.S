    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r15        # r15 = x1
    movq    %rdx, %r13        # r13 = x2
    movq    %rcx, %rbx        # rbx = y_1
    movq    %r8,  %r12        # r12 = y_2
    movq    %r9,  %r11        # r11 = A

    # ===== Part 1: x1[i] += dot(A[i*n .. i*n+n-1], y_1) =====
    xorq    %r10, %r10        # r10 = i (row index)
.Lx1_row:
    cmpq    %r14, %r10
    jge     .Lx1_end

    # Compute &A[i*n]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    leaq    (%r11, %rcx, 8), %rdi   # rdi = &A[i*n]

    # Pointers for inner loop
    movq    %rdi, %rsi            # rsi = A row (advances)
    movq    %rbx, %rdx            # rdx = y_1 (advances)

    # Accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   # vector acc
    xorpd   %xmm1, %xmm1          # scalar tail acc

    # Vector main loop (4 doubles per iteration)
    movq    %r14, %rcx
    shrq    $2, %rcx
.Lx1_vec:
    testq   %rcx, %rcx
    jz      .Lx1_tail
    vmovupd (%rdx), %ymm2         # ymm2 = y_1[j..j+3]
    vmulpd  (%rsi), %ymm2, %ymm2  # ymm2 = A[i*n+j..j+3] * y_1[j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0   # acc += ymm2
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jmp     .Lx1_vec

.Lx1_tail:
    # Remaining n % 4 elements
    movq    %r14, %rcx
    andq    $3, %rcx
.Lx1_tail_loop:
    testq   %rcx, %rcx
    jz      .Lx1_sum
    movsd   (%rdx), %xmm2
    mulsd   (%rsi), %xmm2         # xmm2 = A[i*n+j] * y_1[j]
    addsd   %xmm2, %xmm1          # scalar_acc += xmm2
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lx1_tail_loop

.Lx1_sum:
    # Horizontal sum of ymm0 (4 elements)
    vextractf128 $1, %ymm0, %xmm2  # xmm2 = [s2, s3]
    addpd    %xmm2, %xmm0          # xmm0 = [s0+s2, s1+s3]
    shufpd   $5, %xmm0, %xmm2      # xmm2 = [s1+s3, s0+s2]
    addpd    %xmm2, %xmm0          # xmm0 = [total, total]
    addsd    %xmm1, %xmm0          # add scalar tail

    # x1[i] += result
    movsd    (%r15, %r10, 8), %xmm2
    addsd    %xmm0, %xmm2
    movsd    %xmm2, (%r15, %r10, 8)

    incq     %r10
    jmp      .Lx1_row
.Lx1_end:

    # ===== Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] =====
    # Loop order: for j, for i: x2[i] += y_2[j] * A[j*n+i]
    xorq    %r10, %r10        # r10 = j
.Lx2_row:
    cmpq    %r14, %r10
    jge     .Lx2_end

    # Compute &A[j*n]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    leaq    (%r11, %rcx, 8), %rdi   # rdi = &A[j*n]

    # Broadcast y_2[j]
    movsd   (%r12, %r10, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Pointers
    movq    %rdi, %rsi            # rsi = A row j (advances)
    movq    %r13, %rdx            # rdx = x2 (advances)

    # Vector main loop (4 doubles per iteration)
    movq    %r14, %rcx
    shrq    $2, %rcx
.Lx2_vec:
    testq   %rcx, %rcx
    jz      .Lx2_tail
    vmovupd (%rdx), %ymm2         # ymm2 = x2[i..i+3]
    vmulpd  (%rsi), %ymm1, %ymm3  # ymm3 = A[j*n+i..i+3] * y_2[j]
    vaddpd  %ymm3, %ymm2, %ymm2   # x2[i..i+3] += ymm3
    vmovupd %ymm2, (%rdx)         # store back
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jmp     .Lx2_vec

.Lx2_tail:
    # Remaining n % 4 elements
    movq    %r14, %rcx
    andq    $3, %rcx
.Lx2_tail_loop:
    testq   %rcx, %rcx
    jz      .Lx2_next_j
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2          # xmm2 = A[j*n+i] * y_2[j]
    movsd   (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lx2_tail_loop

.Lx2_next_j:
    incq     %r10
    jmp      .Lx2_row
.Lx2_end:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
