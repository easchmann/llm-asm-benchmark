# gemm(ni, nj, nk, alpha, beta, C, A, B)
#   C = alpha*A*B + beta*C
#   A: ni x nk, B: nk x nj, C: ni x nj, all row-major, doubles.
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX (256-bit) + AVX2 vbroadcastsd; no FMA, no AVX-512.

    .text
    .globl gemm
gemm:
    # Save callee-saved registers; +8 keeps rsp 16-byte aligned.
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8

    # --- argument latch ---
    # rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    mov     r10, rdi                # r10 = i-loop countdown (ni)
    mov     r12, rsi
    shl     r12, 3                  # r12 = row stride bytes for B and C = nj*8
    mov     r13, rdx
    shl     r13, 3                  # r13 = row stride bytes for A = nk*8
    # rdx is kept as nk (k-loop trip count)

    # broadcast alpha and beta to full ymm registers (AVX2)
    vbroadcastsd    ymm4, xmm0      # ymm4 = alpha *4
    vbroadcastsd    ymm5, xmm1      # ymm5 = beta  *4

    mov     rbx, rcx                # rbx = current row of C
    mov     rbp, r8                 # rbp = current row of A
    # r9 keeps B base throughout

    # r8 = vector j-block byte limit = (nj & ~3)*8
    #     (== nj*8 with low 5 bits cleared, since nj*8 mod 32 == (nj mod 4)*8)
    mov     r8, r12
    and     r8, -32

# ======================= outer loop over rows i =======================
.Li_loop:
    xor     r14d, r14d              # r14 = within-row byte offset (j*8)

    # -------- vector part: full 4-column blocks, r14 = 0..r8 step 32 --------
.Ljvec:
    cmp     r14, r8                 # top-tested: nj < 4 falls straight through
    jae     .Lscalar

    vxorpd  ymm0, ymm0, ymm0        # accumulator = 0
    lea     r11, [r9 + r14]         # r11 = B + 0*nj*8 + j*8
    xor     r15d, r15d              # r15 = k byte offset in A row (0..nk*8)

.Lkvec:
    vbroadcastsd    ymm1, [rbp + r15]   # A(i,k)
    vmovupd ymm2, [r11]             # B(k, j..j+3)
    vmulpd  ymm2, ymm2, ymm1
    vaddpd  ymm0, ymm0, ymm2        # acc += A(i,k) * B(k,j..j+3)
    add     r11, r12                # next B row (B row stride = nj*8)
    add     r15, 8
    cmp     r15, r13
    jb      .Lkvec

    vmulpd  ymm0, ymm0, ymm4        # alpha * (A*B block)
    vmovupd ymm3, [rbx + r14]       # C(i, j..j+3)
    vmulpd  ymm3, ymm3, ymm5        # beta * C
    vaddpd  ymm0, ymm0, ymm3
    vmovupd [rbx + r14], ymm0       # store back, unaligned (rows are only
                                    # guaranteed 8-byte aligned)
    add     r14, 32
    jmp     .Ljvec

    # -------- scalar part: remaining (nj mod 4) columns --------
    # On entry r14 == r8 exactly (limit is a multiple of 32, steps are 32).
.Lscalar:
    cmp     r14, r12                # r14 < nj*8 ?
    jae     .Lnextrow

    pxor    xmm6, xmm6              # scalar accumulator = 0
    lea     r11, [r9 + r14]         # r11 = B + k*nj*8 + j*8 walking down rows
    xor     r15d, r15d

.Lkscalar:
    movsd   xmm7, [rbp + r15]       # A(i,k)
    mulsd   xmm7, [r11]             # * B(k,j)
    addsd   xmm6, xmm7
    add     r11, r12
    add     r15, 8
    cmp     r15, r13
    jb      .Lkscalar

    mulsd   xmm6, xmm0              # alpha * acc
    movsd   xmm7, [rbx + r14]       # C(i,j)
    mulsd   xmm7, xmm1              # beta * C
    addsd   xmm6, xmm7
    movsd   [rbx + r14], xmm6       # store back

    add     r14, 8
    jmp     .Lscalar

    # -------- advance to the next row --------
.Lnextrow:
    add     rbx, r12                # C row += nj*8
    add     rbp, r13                # A row += nk*8
    dec     r10
    jnz     .Li_loop

    # -------- epilogue --------
    vzeroupper
    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
