.globl mm2
mm2:
    # Prologue: save callee-saved registers and align stack to 16 bytes
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack to 16 bytes (6*8+8=56, 8+56=64 mod 16=0)

    # Load arguments (System V AMD64 ABI)
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # Stack (after 6 pushes + 8 alignment = 56 bytes):
    #   B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    movq    %rdi, %r14            # r14 = ni (saved for both loops)
    movq    %rsi, %r12            # r12 = nj
    movq    %r8, %rbx             # rbx = tmp base
    movq    %rbx, -16(%rsp)       # save tmp base for second multiplication (red zone)
    movq    %r9, %r8              # r8 = A base
    movq    56(%rsp), %r13        # r13 = B base
    movq    64(%rsp), %r15        # r15 = C base
    movq    72(%rsp), %rax        # rax = D base
    movq    %rax, -8(%rsp)        # save D base (red zone)

    # Broadcast constants to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha (4 copies)
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta

    # Compute byte strides
    movq    %r12, %rbp
    salq    $3, %rbp              # rbp = stride_nj = nj * 8
    movq    %rdx, %r10
    salq    $3, %r10              # r10 = stride_nk = nk * 8
    movq    %rcx, %r11
    salq    $3, %r11              # r11 = stride_nl = nl * 8

    # Vector loop limits (stride - 32). If negative, vector loop skipped.
    leaq    -32(%rbp), %rax
    movq    %rax, %r9             # r9 = vec_limit_nj
    leaq    -32(%r11), %rax
    movq    %rax, %rcx            # rcx = vec_limit_nl

    # ============================================================
    # First multiplication: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # ============================================================
    movq    %r14, %rax            # rax = ni counter
    testq   %rax, %rax
    jz      .Lfirst_done
.Lfirst_i_loop:
    # tmp_row = rbx, A_row = r8, B_row = r13 (for k=0)
    # k = 0: initialize tmp_row = alpha * A[i][0] * B[0][:]
    movsd   (%r8), %xmm3          # load A[i][0]
    mulsd   %xmm0, %xmm3          # xmm3 = alpha * A[i][0]
    vbroadcastsd %xmm3, %ymm3     # ymm3 = a0

    xorq    %rdx, %rdx            # rdx = offset = 0

    # Vector part for k=0
    cmpq    %r9, %rdx
    ja      .Lfirst_k0_scalar
.Lfirst_k0_vec:
    vmovupd (%r13, %rdx), %ymm4   # load B[0][offset]
    vmulpd  %ymm3, %ymm4, %ymm4   # a0 * B
    vmovupd %ymm4, (%rbx, %rdx)   # store to tmp_row
    addq    $32, %rdx
    cmpq    %r9, %rdx
    jbe     .Lfirst_k0_vec

    # Scalar remainder for k=0
.Lfirst_k0_scalar:
    cmpq    %rbp, %rdx
    jae     .Lfirst_k0_done
    movsd   (%r13, %rdx), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, (%rbx, %rdx)
    addq    $8, %rdx
    jmp     .Lfirst_k0_scalar

.Lfirst_k0_done:
    # If nk == 1, skip accumulation loop
    movq    %r10, %rsi
    sarq    $3, %rsi              # rsi = nk
    decq    %rsi
    jz      .Lfirst_i_advance

    # Prepare for k=1..nk-1
    addq    $8, %r8               # A_row += 8 (point to A[i][1])
    addq    %rbp, %r13            # B_row += stride_nj (point to B[1][:])

.Lfirst_k_loop:
    # Load a = alpha * *A_row
    movsd   (%r8), %xmm3
    mulsd   %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rdx, %rdx            # offset = 0

    # Vector part
    cmpq    %r9, %rdx
    ja      .Lfirst_k_scalar
.Lfirst_k_vec:
    vmovupd (%rbx, %rdx), %ymm4   # load tmp_row[offset]
    vmovupd (%r13, %rdx), %ymm5   # load B_row[offset]
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx, %rdx)
    addq    $32, %rdx
    cmpq    %r9, %rdx
    jbe     .Lfirst_k_vec

    # Scalar remainder
.Lfirst_k_scalar:
    cmpq    %rbp, %rdx
    jae     .Lfirst_k_done
    movsd   (%rbx, %rdx), %xmm4
    movsd   (%r13, %rdx), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rbx, %rdx)
    addq    $8, %rdx
    jmp     .Lfirst_k_scalar

.Lfirst_k_done:
    addq    $8, %r8               # A_row += 8
    addq    %rbp, %r13            # B_row += stride_nj
    decq    %rsi
    jnz     .Lfirst_k_loop

    # Advance to next i
.Lfirst_i_advance:
    addq    %rbp, %rbx            # tmp_row += stride_nj
    addq    %r10, %r8             # A_row += stride_nk
    movq    56(%rsp), %r13        # reload B base
    decq    %rax
    jnz     .Lfirst_i_loop

.Lfirst_done:
    # ============================================================
    # Second multiplication: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # ============================================================
    movq    -8(%rsp), %r10        # r10 = D base (will become D_row)
    movq    -16(%rsp), %r8        # r8 = tmp base (will become tmp_row)
    movq    %r14, %rax            # rax = ni counter
    testq   %rax, %rax
    jz      .Lsecond_done
.Lsecond_i_loop:
    # D_row = r10, tmp_row = r8, C_row = r15 (for k=0)
    movsd   (%r8), %xmm3          # t = tmp_row[0]
    vbroadcastsd %xmm3, %ymm3

    xorq    %rdx, %rdx            # offset = 0
    cmpq    %rcx, %rdx
    ja      .Lsecond_k0_scalar
.Lsecond_k0_vec:
    vmovupd (%r10, %rdx), %ymm4   # load D_row
    vmulpd  %ymm1, %ymm4, %ymm4   # beta * D
    vmovupd (%r15, %rdx), %ymm5   # load C_row
    vmulpd  %ymm3, %ymm5, %ymm5   # t * C
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r10, %rdx)   # store D
    addq    $32, %rdx
    cmpq    %rcx, %rdx
    jbe     .Lsecond_k0_vec
.Lsecond_k0_scalar:
    cmpq    %r11, %rdx
    jae     .Lsecond_k0_done
    movsd   (%r10, %rdx), %xmm4
    mulsd   %xmm1, %xmm4          # beta * D
    movsd   (%r15, %rdx), %xmm5
    mulsd   %xmm3, %xmm5          # t * C
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r10, %rdx)
    addq    $8, %rdx
    jmp     .Lsecond_k0_scalar
.Lsecond_k0_done:
    # Check nj
    movq    %r12, %rsi            # rsi = nj
    decq    %rsi
    jz      .Lsecond_i_advance

    addq    $8, %r8               # tmp_row += 8
    addq    %rbp, %r15            # C_row += stride_nj

.Lsecond_k_loop:
    movsd   (%r8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rdx, %rdx
    cmpq    %rcx, %rdx
    ja      .Lsecond_k_scalar
.Lsecond_k_vec:
    vmovupd (%r10, %rdx), %ymm4   # load D_row
    vmovupd (%r15, %rdx), %ymm5   # load C_row
    vmulpd  %ymm3, %ymm5, %ymm5   # t * C
    vaddpd  %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%r10, %rdx)
    addq    $32, %rdx
    cmpq    %rcx, %rdx
    jbe     .Lsecond_k_vec
.Lsecond_k_scalar:
    cmpq    %r11, %rdx
    jae     .Lsecond_k_done
    movsd   (%r10, %rdx), %xmm4
    movsd   (%r15, %rdx), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r10, %rdx)
    addq    $8, %rdx
    jmp     .Lsecond_k_scalar
.Lsecond_k_done:
    addq    $8, %r8
    addq    %rbp, %r15
    decq    %rsi
    jnz     .Lsecond_k_loop

.Lsecond_i_advance:
    addq    %r11, %r10            # D_row += stride_nl
    addq    %rbp, %r8             # tmp_row += stride_nj
    movq    64(%rsp), %r15        # reload C base
    decq    %rax
    jnz     .Lsecond_i_loop

.Lsecond_done:
    # Epilogue
    addq    $8, %rsp              # remove alignment padding
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
