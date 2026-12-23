# gemm(ni, nj, nk, alpha, beta, C, A, B)
#   C = alpha*A*B + beta*C
#   A: ni x nk, B: nk x nj, C: ni x nj, all row-major, doubles.
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX (256-bit); no FMA, no AVX-512.  Vector 4-column blocks,
# scalar remainder for (nj mod 4) columns.
#
# ni->%rdi  nj->%rsi  nk->%rdx  alpha->%xmm0  beta->%xmm1
# C->%rcx   A->%r8    B->%r9
#
# NOTE: alpha/beta are broadcast into ymm4/ymm5; their low lanes
# (xmm4/xmm5) are then reused as the scalar alpha/beta in the
# remainder path.  xmm0/xmm1 must NOT be assumed live, because
# 256-bit ops on ymm0..ymm3 destroy xmm0..xmm3.

    .text
    .globl gemm
gemm:
    # Save callee-saved registers; +16 provides 16 bytes of stack for
    # copies of alpha/beta used by the broadcasts.
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp

    # --- argument latch ---
    mov     %rdi, %r10              # %r10 = i-loop countdown (ni)
    mov     %rsi, %r12
    shl     $3, %r12                # %r12 = row stride bytes for B and C = nj*8
    mov     %rdx, %r13
    shl     $3, %r13                # %r13 = k-limit in bytes for A row = nk*8

    # broadcast alpha and beta: store to stack, load with AVX1 m64 broadcast
    movsd   %xmm0, (%rsp)
    movsd   %xmm1, 8(%rsp)
    vbroadcastsd    (%rsp), %ymm4   # %ymm4 = alpha in all 4 lanes (low = alpha)
    vbroadcastsd    8(%rsp), %ymm5  # %ymm5 = beta  in all 4 lanes (low = beta)

    mov     %rcx, %rbx              # %rbx = current row of C
    mov     %r8, %rbp               # %rbp = current row of A
    # %r9 keeps the B base throughout

    # %r8 = vector j-block byte limit = (nj & ~3)*8
    #     (== nj*8 with low 5 bits cleared, since nj*8 mod 32 == (nj mod 4)*8)
    mov     %r12, %r8
    and     $-32, %r8

# ======================= outer loop over rows i =======================
.Li_loop:
    xor     %r14d, %r14d            # %r14 = within-row byte offset (j*8)

    # -------- vector part: full 4-column blocks, r14 = 0..r8 step 32 --------
.Ljvec:
    cmp     %r8, %r14               # top-tested: nj < 4 falls straight through
    jae     .Lscalar

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0 (clobbers xmm0 - fine,
                                    # alpha lives in ymm4/xmm4)
    lea     (%r9,%r14,1), %r11      # %r11 = B + 0*nj*8 + j*8
    xor     %r15d, %r15d            # %r15 = k byte offset in A row (0..nk*8)

.Lkvec:
    vbroadcastsd    (%rbp,%r15), %ymm1  # A(i,k) broadcast to all 4 lanes
    vmovupd (%r11), %ymm2           # B(k, j..j+3)
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # acc += A(i,k) * B(k,j..j+3)
    add     %r12, %r11              # next B row (B row stride = nj*8)
    add     $8, %r15
    cmp     %r13, %r15
    jb      .Lkvec

    vmulpd  %ymm4, %ymm0, %ymm0     # alpha * (A*B block)
    vmovupd (%rbx,%r14), %ymm3      # C(i, j..j+3)
    vmulpd  %ymm5, %ymm3, %ymm3     # beta * C
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r14)      # store back, unaligned (rows are only
                                    # guaranteed 8-byte aligned)
    add     $32, %r14
    jmp     .Ljvec

    # -------- scalar part: remaining (nj mod 4) columns --------
    # On entry %r14 == %r8 exactly (limit is a multiple of 32, steps are 32).
    # Uses xmm4 = alpha, xmm5 = beta (low lanes of the broadcasts);
    # xmm0/xmm1/xmm2/xmm3 must not be trusted here.
.Lscalar:
    cmp     %r12, %r14              # r14 < nj*8 ?
    jae     .Lnextrow

    pxor    %xmm6, %xmm6            # scalar accumulator = 0
    lea     (%r9,%r14,1), %r11      # %r11 walks down B rows at column j
    xor     %r15d, %r15d

.Lkscalar:
    movsd   (%rbp,%r15), %xmm7      # A(i,k)
    mulsd   (%r11), %xmm7           # * B(k,j)
    addsd   %xmm7, %xmm6
    add     %r12, %r11
    add     $8, %r15
    cmp     %r13, %r15
    jb      .Lkscalar

    mulsd   %xmm4, %xmm6            # alpha * acc  (xmm4 = alpha)
    movsd   (%rbx,%r14), %xmm7      # C(i,j)
    mulsd   %xmm5, %xmm7            # beta * C     (xmm5 = beta)
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%rbx,%r14)      # store back

    add     $8, %r14
    jmp     .Lscalar

    # -------- advance to the next row --------
.Lnextrow:
    add     %r12, %rbx              # C row += nj*8
    add     %r13, %rbp              # A row += nk*8
    dec     %r10
    jnz     .Li_loop

    # -------- epilogue --------
    vzeroupper
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
