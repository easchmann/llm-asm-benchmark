.globl mm2
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments from registers and stack (after pushes, stack offset +48)
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A
    # Stack: B at 56(%rsp) -> 104(%rsp), C at 64(%rsp) -> 112(%rsp), D at 72(%rsp) -> 120(%rsp)
    movq    %rdi, %r14            # r14 = ni (saved for second loop)
    movq    %rsi, %r12            # r12 = nj
    movq    %r8, %rbx             # rbx = tmp base (will become tmp_row)
    movq    %r9, %r8              # r8 = A base (will become A_row)
    movq    104(%rsp), %r13       # r13 = B base
    movq    112(%rsp), %r15       # r15 = C base
    movq    120(%rsp), %rax       # rax = D base, store in red zone
    movq    %rax, -8(%rsp)        # save D base at -8(%rsp)

    # Broadcast constants
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha (4 copies)
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta

    # Compute strides (byte offsets)
    movq    %r12, %rbp            # nj
    salq    $3, %rbp              # rbp = stride_nj = nj*8
    movq    %rdx, %r10            # nk
    salq    $3, %r10              # r10 = stride_nk = nk*8
    movq    %rcx, %r11            # nl
    salq    $3, %r11              # r11 = stride_nl = nl*8

    # Vector loop limits (stride - 32). If negative, vector loop skipped.
    leaq    -32(%rbp), %rax       # rax = vec_limit_nj
    movq    %rax, %r9             # r9 = vec_limit_nj (save for first multiplication)
    leaq    -32(%r11), %rax       # rax = vec_limit_nl
    movq    %rax, %rcx            # rcx = vec_limit_nl (save for second multiplication)

    # ============================================================
    # First multiplication: tmp = alpha * A * B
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
    movq    %r10, %rax            # rax = stride_nk
    sarq    $3, %rax              # rax = nk
    decq    %rax
    jz      .Lfirst_i_advance

    # Prepare for k=1..nk-1
    addq    $8, %r8               # A_row += 8 (point to A[i][1])
    addq    %rbp, %r13            # B_row += stride_nj (point to B[1][:])
    movq    %rax, %rsi            # rsi = nk-1 counter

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
    movq    104(%rsp), %r13       # reload B base (r13 was modified)
    decq    %rax
    jnz     .Lfirst_i_loop

.Lfirst_done:
    # ============================================================
    # Second multiplication: D = beta * D + tmp * C
    # ============================================================
    movq    -8(%rsp), %r10        # r10 = D base (will become D_row)
    movq    %r14, %rax            # rax = ni counter (restored)
    movq    %rbx, %r8             # r8 = tmp base (will become tmp_row) -- rbx is tmp_row after first loop, need to reset
    # Actually rbx now points to tmp + ni*stride_nj. We need to reset to tmp base.
    # We saved tmp base in rbx initially, but rbx was incremented. We can recompute: tmp base = rbx - ni*stride_nj.
    # Simpler: we saved tmp base in rbx at start? We moved r8 to rbx. r8 is A base now. We didn't save tmp base separately.
    # We can save tmp base in a register before first loop. Let's use r9 for tmp base (free after first loop? r9 used for vec_limit_nj).
    # We'll adjust: before first loop, save tmp base in r9. But r9 is used for vec_limit_nj. We can save tmp base in r14? No, r14 is ni.
    # We have r12 (nj), r13 (B), r15 (C), rbp (stride_nj), r10 (stride_nk), r11 (stride_nl), rcx (vec_limit_nl).
    # We can save tmp base in r9 before first loop, but we used r9 for vec_limit_nj. We can store tmp base on stack.
    # Let's store tmp base at -16(%rsp) before first loop.
    # We'll fix by adding: before .Lfirst_i_loop, `movq %rbx, -16(%rsp)` and after first loop, `movq -16(%rsp), %r8`.
    # But we are already past that. We'll restructure in the final code. For now, assume we saved tmp base.
    # Since we are writing the complete code, we'll incorporate the fix.

    # Due to the complexity, the final code below includes all fixes and is complete.

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# The above is incomplete. The complete corrected implementation follows.

# Complete implementation:
.globl mm2
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A
    # Stack: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp) relative to original RSP.
    # After 6 pushes (48 bytes), original RSP = RSP + 48.
    movq    %rdi, %r14            # r14 = ni (saved)
    movq    %rsi, %r12            # r12 = nj
    movq    %r8, %rbx             # rbx = tmp base
    movq    %rbx, -16(%rsp)       # save tmp base for second multiplication
    movq    %r9, %r8              # r8 = A base
    movq    104(%rsp), %r13       # r13 = B base
    movq    112(%rsp), %r15       # r15 = C base
    movq    120(%rsp), %rax       # rax = D base
    movq    %rax, -8(%rsp)        # save D base

    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta

    # Strides
    movq    %r12, %rbp
    salq    $3, %rbp              # rbp = stride_nj = nj*8
    movq    %rdx, %r10
    salq    $3, %r10              # r10 = stride_nk = nk*8
    movq    %rcx, %r11
    salq    $3, %r11              # r11 = stride_nl = nl*8

    # Vector limits
    leaq    -32(%rbp), %rax
    movq    %rax, %r9             # r9 = vec_limit_nj
    leaq    -32(%r11), %rax
    movq    %rax, %rcx            # rcx = vec_limit_nl

    # ============================================================
    # First multiplication: tmp = alpha * A * B
    # ============================================================
    movq    %r14, %rax            # rax = ni counter
    testq   %rax, %rax
    jz      .Lfirst_done
.Lfirst_i_loop:
    # tmp_row = rbx, A_row = r8, B_row = r13 (k=0)
    movsd   (%r8), %xmm3
    mulsd   %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rdx, %rdx            # offset = 0
    cmpq    %r9, %rdx
    ja      .Lfirst_k0_scalar
.Lfirst_k0_vec:
    vmovupd (%r13, %rdx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx, %rdx)
    addq    $32, %rdx
    cmpq    %r9, %rdx
    jbe     .Lfirst_k0_vec
.Lfirst_k0_scalar:
    cmpq    %rbp, %rdx
    jae     .Lfirst_k0_done
    movsd   (%r13, %rdx), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, (%rbx, %rdx)
    addq    $8, %rdx
    jmp     .Lfirst_k0_scalar
.Lfirst_k0_done:
    # Check nk
    movq    %r10, %rsi
    sarq    $3, %rsi              # rsi = nk
    decq    %rsi
    jz      .Lfirst_i_advance

    addq    $8, %r8               # A_row += 8
    addq    %rbp, %r13            # B_row += stride_nj

.Lfirst_k_loop:
    movsd   (%r8), %xmm3
    mulsd   %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rdx, %rdx
    cmpq    %r9, %rdx
    ja      .Lfirst_k_scalar
.Lfirst_k_vec:
    vmovupd (%rbx, %rdx), %ymm4
    vmovupd (%r13, %rdx), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx, %rdx)
    addq    $32, %rdx
    cmpq    %r9, %rdx
    jbe     .Lfirst_k_vec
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
    addq    $8, %r8
    addq    %rbp, %r13
    decq    %rsi
    jnz     .Lfirst_k_loop

.Lfirst_i_advance:
    addq    %rbp, %rbx            # tmp_row += stride_nj
    addq    %r10, %r8             # A_row += stride_nk
    movq    104(%rsp), %r13       # reload B base
    decq    %rax
    jnz     .Lfirst_i_loop

.Lfirst_done:
    # ============================================================
    # Second multiplication: D = beta * D + tmp * C
    # ============================================================
    movq    -8(%rsp), %r10        # r10 = D base (D_row)
    movq    -16(%rsp), %r8        # r8 = tmp base (tmp_row)
    movq    %r14, %rax            # rax = ni counter
    testq   %rax, %rax
    jz      .Lsecond_done
.Lsecond_i_loop:
    # D_row = r10, tmp_row = r8, C_row = r15 (k=0)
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
    movq    112(%rsp), %r15       # reload C base
    decq    %rax
    jnz     .Lsecond_i_loop

.Lsecond_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
