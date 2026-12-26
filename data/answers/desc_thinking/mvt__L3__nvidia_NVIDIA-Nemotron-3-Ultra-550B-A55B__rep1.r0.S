.text
.globl mvt
.type mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -8
    .cfi_offset %r12, -16

    movq    %rdi, %rbx            # rbx = n
    # rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    # ------------------------------------------------------------
    # First loop: x1 += A * y_1
    # ------------------------------------------------------------
    xorq    %r10, %r10            # i = 0
.Lloop_i1:
    imulq   %rbx, %r10, %r12      # r12 = i * n
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar accumulator = 0
    xorq    %r11, %r11            # j = 0

.Lloop_j1_vec:
    cmpq    %rbx, %r11
    jge     .Lloop_j1_vec_end
    vmovupd (%rcx,%r11,8), %ymm1              # load 4 y_1[j]
    vmovupd (%r9,%r12,8,%r11,8), %ymm2        # load 4 A[i*n + j]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Lloop_j1_vec

.Lloop_j1_vec_end:
.Lloop_j1_scalar:
    cmpq    %rbx, %r11
    jge     .Lloop_j1_scalar_end
    vmovsd  (%rcx,%r11,8), %xmm1
    vmovsd  (%r9,%r12,8,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    incq    %r11
    jmp     .Lloop_j1_scalar

.Lloop_j1_scalar_end:
    # Horizontal sum of ymm0 into xmm5
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5

    # x1[i] += sum
    vmovsd  (%rsi,%r10,8), %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    incq    %r10
    cmpq    %rbx, %r10
    jl      .Lloop_i1

    # ------------------------------------------------------------
    # Second loop: x2 += A^T * y_2
    # ------------------------------------------------------------
    xorq    %r10, %r10            # j = 0
.Lloop_j2:
    vmovsd  (%r8,%r10,8), %xmm13          # y2j
    vbroadcastsd %xmm13, %ymm13           # broadcast to all lanes
    imulq   %rbx, %r10, %r12              # r12 = j * n
    xorq    %r11, %r11                    # i = 0

.Lloop_i2_vec:
    cmpq    %rbx, %r11
    jge     .Lloop_i2_vec_end
    vmovupd (%r9,%r12,8,%r11,8), %ymm0    # load 4 A[j*n + i]
    vmovupd (%rdx,%r11,8), %ymm1          # load 4 x2[i]
    vmulpd  %ymm13, %ymm0, %ymm2          # ymm2 = A * y2j
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)          # store 4 x2[i]
    addq    $4, %r11
    jmp     .Lloop_i2_vec

.Lloop_i2_vec_end:
.Lloop_i2_scalar:
    cmpq    %rbx, %r11
    jge     .Lloop_i2_scalar_end
    vmovsd  (%r9,%r12,8,%r11,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%rdx,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r11,8)
    incq    %r11
    jmp     .Lloop_i2_scalar

.Lloop_i2_scalar_end:
    incq    %r10
    cmpq    %rbx, %r10
    jl      .Lloop_j2

    popq    %r12
    popq    %rbx
    ret
.size mvt, .-mvt
