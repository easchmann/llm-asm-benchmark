# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha*(A*x) + beta*(B*x).
# Pass 1: tmp[i] = dot(A row i, x)              (unscaled)
# Pass 2: y[i]   = alpha*tmp[i] + beta*dot(B row i, x)
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (256-bit)
# for the dot products and SSE2 scalar ops for tails/scaling.
# No calls, no AVX-512.
#
# Register/range note: the DOTROW macro clobbers %rax, %rdx, %rsi and
# %r11. The System V argument registers holding A (%rsi) and B (%rdx)
# are therefore copied into callee-saved registers immediately: A's base
# is folded into the A-end limit and the walking row pointer, and B's
# base is stashed in %rdi (n has already been consumed from %rdi by
# then) so it survives pass 1 intact.

    .text
    .p2align 4
    .globl gesummv

# ---------------------------------------------------------------------------
# Macro DOTROW
#
# Computes the dot product of one matrix row against x, leaving the result
# in the low double of %xmm2 (vector-lane sums and scalar tail both added).
#
# Expected on entry:
#   %rbx = row base pointer (element (i,j) at rbx + 8*j)
#   %r10 = row length in bytes (8*n)
#   %r12 = x base pointer (x[j] at r12 + 8*j)
#
# Clobbers: %r11, %rax, %rsi, %rdx, %xmm2, %xmm3, %xmm6, %ymm4, %ymm5.
# Preserves: %rbx, %r10, %r12, %rdi, %xmm0 (alpha), %xmm1 (beta).
#
# Loop structure:
#   - 64-byte stride pass with two accumulators (ymm4, ymm5) to break the
#     multiply-add dependency chain,
#   - 32-byte stride pass (single accumulator ymm4) for multiples of 4,
#   - scalar tail loop for the 0-3 leftover doubles,
#   - horizontal reduction of both accumulators into xmm2.
# All vector loads are vmovupd / scalar accesses movsd: no alignment
# assumptions of any kind (n is a runtime argument).
# ---------------------------------------------------------------------------
    .macro DOTROW
    movq    %rbx, %r11              # r11 = walk pointer within the row
    leaq    (%rbx,%r10), %rax       # rax = one-past end of the row
    movq    %r12, %rsi              # rsi = walk pointer into x
    vxorpd  %ymm4, %ymm4, %ymm4     # accumulator 1
    vxorpd  %ymm5, %ymm5, %ymm5     # accumulator 2
.Lm\@_vec64:
    movq    %rax, %rdx
    subq    %r11, %rdx              # rdx = bytes remaining in row
    cmpq    $64, %rdx
    jb      .Lm\@_vec32
    vmovupd (%rsi), %ymm2           # x[j..j+3]
    vmovupd (%r11), %ymm3           # row[j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd 32(%rsi), %ymm2         # x[j+4..j+7]
    vmovupd 32(%r11), %ymm3         # row[j+4..j+7]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    addq    $64, %r11
    addq    $64, %rsi
    jmp     .Lm\@_vec64
.Lm\@_vec32:
    cmpq    $32, %rdx
    jb      .Lm\@_scal
    vmovupd (%rsi), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $32, %r11
    addq    $32, %rsi
    movq    %rax, %rdx
    subq    %r11, %rdx
    jmp     .Lm\@_vec32
.Lm\@_scal:
    vxorpd  %xmm2, %xmm2, %xmm2     # scalar tail accumulator
.Lm\@_scloop:
    cmpq    %rax, %r11
    jae     .Lm\@_red
    movsd   (%r11), %xmm6
    mulsd   (%rsi), %xmm6
    addsd   %xmm6, %xmm2
    addq    $8, %r11
    addq    $8, %rsi
    jmp     .Lm\@_scloop
.Lm\@_red:
    # horizontal reduction of ymm4: lane 0 of xmm3 gets the 4-lane sum
    vextractf128 $1, %ymm4, %xmm3
    vaddpd  %xmm4, %xmm3, %xmm3     # [a0+a2, a1+a3]
    vhaddpd %xmm3, %xmm3, %xmm3     # lane 0 = full sum
    addsd   %xmm3, %xmm2
    # horizontal reduction of ymm5
    vextractf128 $1, %ymm5, %xmm3
    vaddpd  %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    .endm

# ---------------------------------------------------------------------------
# gesummv
#
# Arguments (System V):
#   %rdi  = n              %xmm0 = alpha
#   %rsi  = A              %xmm1 = beta
#   %rdx  = B
#   %rcx  = tmp
#   %r8   = x
#   %r9   = y
# ---------------------------------------------------------------------------
    .p2align 4
gesummv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # keep 16-byte parity (hygiene; no calls)

    # ---- internal pointer setup ------------------------------------------
    movq    %r8,  %r12              # r12 = x base (kept for both passes)
    movq    %rcx, %r13              # r13 = tmp (write in pass 1, read in pass 2)

    movq    %rdi, %r10
    shlq    $3,  %r10               # r10 = 8*n (row stride in bytes)

    movq    %rdi, %rax
    imulq   %r10, %rax              # rax = 8*n*n (matrix size in bytes)

    movq    %rsi, %rbp
    addq    %rax, %rbp              # rbp = one-past end of A
    movq    %rdx, %r15
    addq    %rax, %r15              # r15 = one-past end of B

    movq    %rdx, %rdi              # save B base (rdi/n no longer needed);
                                    # %rdx gets clobbered inside DOTROW, so
                                    # stashing B here keeps it valid for pass 2
    movq    %rsi, %rbx              # rbx = current row base of A

    # ---- pass 1: tmp[i] = dot(A row i, x) ---------------------------------
1:  cmpq    %rbp, %rbx
    jae     2f
    DOTROW                          # xmm2 = dot(row, x)
    movsd   %xmm2, (%r13)           # tmp[i]
    addq    $8, %r13
    addq    %r10, %rbx              # advance to the next row
    jmp     1b
2:

    # r13 now sits one-past-the-end of tmp after pass 1's write walk;
    # rewind it to the tmp base so pass 2 reads tmp[0], tmp[1], ...
    subq    %r10, %r13

    # ---- pass 2: y[i] = alpha*tmp[i] + beta*dot(B row i, x) ---------------
    movq    %rdi, %rbx              # rbx = current row base of B (saved copy)
    movq    %r9,  %r14              # r14 = y write pointer
3:  cmpq    %r15, %rbx
    jae     4f
    DOTROW                          # xmm2 = dot(B row, x)
    movsd   (%r13), %xmm3           # tmp[i]
    mulsd   %xmm0, %xmm3            # alpha * tmp[i]
    mulsd   %xmm1, %xmm2            # beta  * dot
    addsd   %xmm3, %xmm2            # sum
    movsd   %xmm2, (%r14)           # y[i] (written, never read)
    addq    $8, %r13
    addq    $8, %r14
    addq    %r10, %rbx
    jmp     3b
4:

    # ---- epilogue ---------------------------------------------------------
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .type   gesummv, @function
    .size   gesummv, .-gesummv
