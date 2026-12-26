# gemm - C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major, 8-byte aligned elements.
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (no AVX-512).

    .text
    .globl  gemm
    .type   gemm, @function
    .align  16
gemm:
    # args: rdi=ni rsi=nj rdx=nk xmm0=alpha xmm1=beta rcx=C r8=A r9=B
    subq    $48, %rsp
    movq    %r9,  (%rsp)             # [rsp+0]  = saved B base pointer
    movq    %rdx, 8(%rsp)            # [rsp+8]  = nk (reload k counter per i)
    movq    %rdi, 32(%rsp)           # [rsp+32] = i down-counter
    vmovsd  %xmm1, 40(%rsp)          # [rsp+40] = beta (xmm1 gets clobbered
                                     #  in the k loop, restore it every row)
    movq    %rsi, %r10
    shlq    $3, %r10                 # r10 = 8*nj : row stride of C and B (bytes)
    movq    %rsi, %rax
    shrq    $4, %rax
    movq    %rax, 16(%rsp)           # [rsp+16] = n16 = nj >> 4
    movq    %rsi, %rax
    shrq    $2, %rax
    andl    $3, %eax
    movq    %rax, 24(%rsp)           # [rsp+24] = n4  = (nj >> 2) & 3
    vbroadcastsd %xmm0, %ymm2        # ymm2 = broadcast(alpha) (kept in a ymm,
                                     #  never clobbered inside the loops)
    movq    %rcx, %r11               # r11 = C base (rcx walks rows from here)

# ---------------- outer loop over i (rows of C) ----------------
.Li_loop:
    xorl    %eax, %eax               # rax = 0 : byte offset within C row (reset EVERY i)
    movq    (%rsp), %r9              # r9 = B base for this i (advances per k)
    vmovsd  40(%rsp), %xmm1          # restore beta (clobbered by scalar tail)

    # ---- beta scaling pass (skip if beta == 1.0) ----
    vcomisd .Lone(%rip), %xmm1
    jp      .Lsc_on                  # unordered (NaN) -> do the literal multiply
    je      .Lsc_off                 # beta == 1.0 -> skip
.Lsc_on:
    vbroadcastsd %xmm1, %ymm1        # ymm1 = broadcast(beta)
    # Tier A: groups of 16 doubles (4 x ymm), unaligned
    movq    16(%rsp), %rsi
    testq   %rsi, %rsi
    jz      .LscA_done
.LscA:
    vmovupd (%rcx,%rax),    %ymm0
    vmulpd  %ymm1, %ymm0,   %ymm0
    vmovupd %ymm0, (%rcx,%rax)
    vmovupd 32(%rcx,%rax),  %ymm0
    vmulpd  %ymm1, %ymm0,   %ymm0
    vmovupd %ymm0, 32(%rcx,%rax)
    vmovupd 64(%rcx,%rax),  %ymm0
    vmulpd  %ymm1, %ymm0,   %ymm0
    vmovupd %ymm0, 64(%rcx,%rax)
    vmovupd 96(%rcx,%rax),  %ymm0
    vmulpd  %ymm1, %ymm0,   %ymm0
    vmovupd %ymm0, 96(%rcx,%rax)
    addq    $128, %rax
    decq    %rsi
    jnz     .LscA
.LscA_done:
    # Tier B: groups of 4 doubles (1 x ymm), unaligned
    movq    24(%rsp), %rdi
    testq   %rdi, %rdi
    jz      .LscB_done
.LscB:
    vmovupd (%rcx,%rax), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax)
    addq    $32, %rax
    decq    %rdi
    jnz     .LscB
.LscB_done:
    # Tier C: scalar remainder (0..3 doubles); xmm1 still holds beta here
.LscC:
    cmpq    %r10, %rax
    jae     .LscC_done
    vmovsd  (%rcx,%rax), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax)
    addq    $8, %rax
    jmp     .LscC
.LscC_done:
.Lsc_off:
    # ---- k loop: rank-1 update C_row += (alpha*A[i][k]) * B_row ----
    movq    8(%rsp), %rdx            # rdx = k down-counter
.Lk_loop:
    xorl    %eax, %eax               # rax = 0 : byte offset within rows
    vmovsd  (%r8), %xmm4             # xmm4 = A[i][k]
    vbroadcastsd %xmm4, %ymm5        # ymm5 = broadcast(A[i][k])
    vmulpd  %ymm2, %ymm5, %ymm5      # ymm5 = broadcast(alpha * A[i][k])
    # Tier A: groups of 16 doubles
    movq    16(%rsp), %rsi
    testq   %rsi, %rsi
    jz      .LkA_done
.LkA:
    vmovupd (%rcx,%rax),    %ymm0
    vmovupd (%r9,%rax),     %ymm6
    vmulpd  %ymm5, %ymm6,   %ymm6
    vaddpd  %ymm6, %ymm0,   %ymm0
    vmovupd %ymm0, (%rcx,%rax)
    vmovupd 32(%rcx,%rax),  %ymm10
    vmovupd 32(%r9,%rax),   %ymm7
    vmulpd  %ymm5, %ymm7,   %ymm7
    vaddpd  %ymm7, %ymm10,  %ymm10
    vmovupd %ymm10, 32(%rcx,%rax)
    vmovupd 64(%rcx,%rax),  %ymm3
    vmovupd 64(%r9,%rax),   %ymm8
    vmulpd  %ymm5, %ymm8,   %ymm8
    vaddpd  %ymm8, %ymm3,   %ymm3
    vmovupd %ymm3, 64(%rcx,%rax)
    vmovupd 96(%rcx,%rax),  %ymm4
    vmovupd 96(%r9,%rax),   %ymm9
    vmulpd  %ymm5, %ymm9,   %ymm9
    vaddpd  %ymm9, %ymm4,   %ymm4
    vmovupd %ymm4, 96(%rcx,%rax)
    addq    $128, %rax
    decq    %rsi
    jnz     .LkA
.LkA_done:
    # Tier B: groups of 4 doubles
    movq    24(%rsp), %rdi
    testq   %rdi, %rdi
    jz      .LkB_done
.LkB:
    vmovupd (%rcx,%rax), %ymm0
    vmovupd (%r9,%rax),  %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax)
    addq    $32, %rax
    decq    %rdi
    jnz     .LkB
.LkB_done:
    # Tier C: scalar remainder (0..3 doubles)
    # NOTE: clobbers xmm0/xmm1; beta is reloaded from [rsp+40] each i row.
.LkC:
    cmpq    %r10, %rax
    jae     .LkC_done
    vmovsd  (%rcx,%rax), %xmm0       # C[i][j]
    vmovsd  (%r9,%rax),  %xmm1       # B[k][j]
    vmulsd  %xmm5, %xmm1, %xmm1      # s * B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0      # C[i][j] + s*B[k][j]
    vmovsd  %xmm0, (%rcx,%rax)
    addq    $8, %rax
    jmp     .LkC
.LkC_done:
    addq    %r10, %r9                # next B row
    addq    $8, %r8                  # next A element (drifts 8*nk per i row)
    decq    %rdx
    jnz     .Lk_loop

    # ---- end of i body ----
    addq    %r10, %rcx               # next C row
    decq    32(%rsp)
    jnz     .Li_loop

.Ldone:
    vzeroupper
    addq    $48, %rsp
    ret

    .section .rodata
    .align 8
.Lone:
    .double 1.0
    .text

    .size gemm, .-gemm
