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

    # ===== Part 1: x1[i] += dot(A[i,:], y_1) =====
    xorq    %r10, %r10        # i = 0
.Lp1_loop:
    cmpq    %r14, %r10
    jge     .Lp1_done

    # rsi = &A[i*n], rdx = &y_1[0]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    leaq    (%r11, %rcx, 8), %rsi
    movq    %rbx, %rdx

    # Accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    xorpd   %xmm3, %xmm3

    # Vector main loop (4 doubles per iteration)
    movq    %r14, %rcx
    shrq    $2, %rcx
    jz      .Lp1_tail

.Lp1_vec:
    vmovupd (%rdx), %ymm2
    vmulpd  (%rsi), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lp1_vec

.Lp1_tail:
    movq    %r14, %rcx
    andq    $3, %rcx
    jz      .Lp1_hsum

.Lp1_tail_loop:
    movsd   (%rdx), %xmm2
    mulsd   (%rsi), %xmm2
    addsd   %xmm2, %xmm3
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lp1_tail_loop

.Lp1_hsum:
    # Horizontal sum of ymm0 using vhaddpd
    vhaddpd %ymm0, %ymm0, %ymm0        # [s0+s1, s0+s1, s2+s3, s2+s3]
    vextractf128 $1, %ymm0, %xmm2      # xmm2 = [s2+s3, s2+s3]
    addpd   %xmm2, %xmm0               # xmm0 = [total, total]
    addsd   %xmm3, %xmm0               # add scalar tail
    movsd   (%r15, %r10, 8), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r15, %r10, 8)

    incq    %r10
    jmp     .Lp1_loop
.Lp1_done:

    # ===== Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] =====
    # Outer-product form: for j: for i: x2[i] += A[j*n+i] * y_2[j]
    xorq    %r10, %r10        # j = 0
.Lp2_loop:
    cmpq    %r14, %r10
    jge     .Lp2_done

    # rsi = &A[j*n], rdx = &x2[0]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    leaq    (%r11, %rcx, 8), %rsi
    movq    %r13, %rdx

    movsd   (%r12, %r10, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vector main loop
    movq    %r14, %rcx
    shrq    $2, %rcx
    jz      .Lp2_tail

.Lp2_vec:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, (%rdx), %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lp2_vec

.Lp2_tail:
    movq    %r14, %rcx
    andq    $3, %rcx
    jz      .Lp2_next_j

.Lp2_tail_loop:
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lp2_tail_loop

.Lp2_next_j:
    incq    %r10
    jmp     .Lp2_loop
.Lp2_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
