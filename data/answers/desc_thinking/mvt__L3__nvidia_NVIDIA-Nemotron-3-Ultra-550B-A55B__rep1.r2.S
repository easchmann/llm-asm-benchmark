.text
.globl mvt
.type mvt, @function
.cfi_startproc
mvt:
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -8
    pushq   %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -16
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -24
    pushq   %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -32

    movq    %rdi, %rbx            # rbx = n
    # rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    # Compute stride = n * 8 (bytes per row)
    imulq   $8, %rbx, %r12        # r12 = stride

    # Compute vector loop limit: largest multiple of 4 <= n
    movq    %rbx, %r14
    andq    $-4, %r14             # r14 = n & ~3 (vec_limit)

    # ------------------------------------------------------------
    # First loop: x1 += A * y_1
    # ------------------------------------------------------------
    xorq    %r10, %r10            # i = 0
    movq    %r9, %r13             # row_ptr = A
.Lloop_i1:
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar accumulator = 0
    xorq    %r11, %r11            # j = 0

.Lloop_j1_vec:
    cmpq    %r14, %r11
    jge     .Lloop_j1_vec_end
    vmovupd (%rcx,%r11,8), %ymm1              # load 4 y_1[j]
    vmovupd (%r13,%r11,8), %ymm2              # load 4 A[i*n + j]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Lloop_j1_vec

.Lloop_j1_vec_end:
.Lloop_j1_scalar:
    cmpq    %rbx, %r11
    jge     .Lloop_j1_scalar_end
    vmovsd  (%rcx,%r11,8), %xmm1
    vmovsd  (%r13,%r11,8), %xmm2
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
    addq    %r12, %r13            # row_ptr += stride
    cmpq    %rbx, %r10
    jl      .Lloop_i1

    # ------------------------------------------------------------
    # Second loop: x2 += A^T * y_2
    # Implemented as x2 += y_2[i] * row_i_of_A for contiguous access
    # ------------------------------------------------------------
    xorq    %r10, %r10            # i = 0
    movq    %r9, %r13             # row_ptr = A
.Lloop_i2:
    vmovsd  (%r8,%r10,8), %xmm13          # y2[i]
    vbroadcastsd %xmm13, %ymm13           # broadcast to all lanes
    xorq    %r11, %r11                    # j = 0

.Lloop_j2_vec:
    cmpq    %r14, %r11
    jge     .Lloop_j2_vec_end
    vmovupd (%r13,%r11,8), %ymm0          # load 4 A[i*n + j]
    vmovupd (%rdx,%r11,8), %ymm1          # load 4 x2[j]
    vmulpd  %ymm13, %ymm0, %ymm2          # ymm2 = A * y2i
    vaddpd  %ymm2, %ymm1, %ymm1           # x2 += ...
    vmovupd %ymm1, (%rdx,%r11,8)          # store 4 x2[j]
    addq    $4, %r11
    jmp     .Lloop_j2_vec

.Lloop_j2_vec_end:
.Lloop_j2_scalar:
    cmpq    %rbx, %r11
    jge     .Lloop_j2_scalar_end
    vmovsd  (%r13,%r11,8), %xmm0          # A[i][j]
    vmulsd  %xmm13, %xmm0, %xmm0          # * y2i
    vaddsd  (%rdx,%r11,8), %xmm0, %xmm0   # + x2[j]
    vmovsd  %xmm0, (%rdx,%r11,8)          # store
    incq    %r11
    jmp     .Lloop_j2_scalar

.Lloop_j2_scalar_end:
    incq    %r10
    addq    %r12, %r13            # row_ptr += stride
    cmpq    %rbx, %r10
    jl      .Lloop_i2

    popq    %r14
    .cfi_def_cfa_offset 32
    popq    %r13
    .cfi_def_cfa_offset 24
    popq    %r12
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size mvt, .-mvt
