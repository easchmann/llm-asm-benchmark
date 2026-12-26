# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Overwrites B in place with
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k*m+i] * B[k*n+j] )
# where all reads see the ORIGINAL B (reference loop order).  A is a
# row-major m x m unit-lower-triangular matrix; only A[k][i] with k > i
# are read.  A is read-only, A and B never overlap.
#
# GNU assembler (AT&T), System V AMD64 Linux.  SSE2/AVX/AVX2 only
# (no FMA, no AVX-512).  All multiply/add operations are performed in
# the same order as the reference C loop, so results match it exactly.
#
# Design: rows of B are finalized top-down, so a row's sources (rows
# k > i) are always still the original values.
#   - Rows are handled in blocks of 4 (remainder rows as a tail).
#   - B columns are handled as full 8-double panels for columns
#     [0, n8) with n8 = n & ~7, plus a scalar pass for [n8, n).
#   - Block [i0, i0+4):
#       Phase A (scale = 1.0, raw partials): in-place adds of the
#         in-block triangle terms (k in (i, i0+4)) to rows i0..i0+2
#         over the full panels.
#       Phase B (per 8-col panel): 4x2 ymm accumulators loaded from
#         the phase-A raw partials, steady loop over k >= i0+4 (one
#         shared source load per k), final store multiplied by alpha.
#       Scalar pass: rows i0..i0+3 over columns [n8, n) with the full
#         k range, raw accumulate then one alpha multiply.
#   - Tail rows use the ROWUPD kernel over the panels with scale =
#     alpha (kernel covers their whole k range) plus the scalar pass.
#
        .section .rodata
        .p2align 5
.Lcon_one:
        .double 1.0, 1.0, 1.0, 1.0

        .text
        .p2align 5
        .globl  trmm
        .type   trmm, @function

# ---------------------------------------------------------------------
# SCRC iid : finalize row (iid) over the scalar remainder columns
#   [n8, n).  Scratch: rax, r9, r11, r12, r13.  Reads rdi=m, rbx=8n,
#   rbp=8m, rcx=B, rdx=A, r8=n8, r15=n-n8, xmm0=alpha.
# ---------------------------------------------------------------------
        .macro  SCRC    iid
        mov     \iid, %rax
        mov     %rax, %r9
        imul    %rbx, %r9               # i*8n
        add     %rcx, %r9               # + B
        lea     (%r9,%r8,8), %r9        # &B[i*n + n8]
        mov     %rax, %r11
        inc     %r11
        imul    %rbp, %r11              # (i+1)*8m
        add     %rdx, %r11              # + A
        lea     (%r11,%rax,8), %r11     # &A[(i+1)*m + i]   (first k row)
        mov     %rdi, %r12
        sub     %rax, %r12
        dec     %r12                    # kcount = m - i - 1
        mov     %r15, %r13              # jcount = n - n8
        call    SCALROW
        .endm

trmm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha (kept hated)
        mov     %rsi, %rbx
        shl     $3, %rbx                # rbx = 8n  (B row stride, bytes)
        mov     %rdi, %rbp
        shl     $3, %rbp                # rbp = 8m  (A row stride, bytes)
        mov     %rsi, %r8
        and     $-8, %r8                # r8 = n8 = n & ~7
        mov     %rsi, %r15
        sub     %r8, %r15               # r15 = n - n8   (0..7)
        xor     %r10d, %r10d            # r10 = i0 (first row of block)

.Lblock:
        vmovapd .Lcon_one(%rip), %ymm15 # ymm15 = 1.0 scale for phase A
        mov     %rdi, %rax
        sub     %r10, %rax              # rows remaining
        cmp     $4, %rax
        jl      .Ltail

        # ---------- Phase A: in-block triangle over the full panels ----
        # row i0+3 is not written here (its in-block k-range is empty).
        mov     %r10, %r11
        mov     $3, %r9
        call    ROWUPD                  # row i0   <- rows i0+1..i0+3
        lea     1(%r10), %rax
        mov     %rax, %r11
        mov     $2, %r9
        call    ROWUPD                  # row i0+1 <- rows i0+2, i0+3
        lea     2(%r10), %rax
        mov     %rax, %r11
        mov     $1, %r9
        call    ROWUPD                  # row i0+2 <- row  i0+3

        # ---------- Phase B: 4-row x 8-col register tile per panel -----
        xor     %r13d, %r13d            # r13 = panel start column
.Lrp:
        cmp     %r8, %r13
        jae     .Lrpdn
        mov     %r10, %rax
        imul    %rbx, %rax
        add     %rcx, %rax              # &B[i0*n]
        lea     (%rax,%r13,8), %rax     # + panel offset (bytes)
        mov     %rax, %r12
        vmovupd (%r12), %ymm1           # acc row i0   (phase-A partials)
        vmovupd 32(%r12), %ymm2
        add     %rbx, %r12
        vmovupd (%r12), %ymm3           # acc row i0+1
        vmovupd 32(%r12), %ymm4
        add     %rbx, %r12
        vmovupd (%r12), %ymm5           # acc row i0+2
        vmovupd 32(%r12), %ymm6
        add     %rbx, %r12
        vmovupd (%r12), %ymm7           # acc row i0+3
        vmovupd 32(%r12), %ymm8
        add     %rbx, %r12              # r12= B source slice, row i0+4
        mov     %r10, %rax
        add     $4, %rax
        imul    %rbp, %rax
        add     %rdx, %rax              # &A[(i0+4)*m]
        lea     (%rax,%r10,8), %r11     # r11 = &A[(i0+4)*m + i0]
        mov     %rdi, %r9
        sub     %r10, %r9
        sub     $4, %r9                 # count = m - i0 - 4  (>= 0)
        jle     .Lrst
.Lrk:
        vbroadcastsd    (%r11), %ymm9   # A[k][i0]
        vbroadcastsd   8(%r11), %ymm10  # A[k][i0+1]
        vbroadcastsd  16(%r11), %ymm11  # A[k][i0+2]
        vbroadcastsd  24(%r11), %ymm12  # A[k][i0+3]
        vmovupd (%r12), %ymm13          # B row k, low half (shared)
        vmovupd 32(%r12), %ymm14        # B row k, high half
        vmulpd  %ymm13, %ymm9,  %ymm15
        vaddpd  %ymm15, %ymm1,  %ymm1
        vmulpd  %ymm14, %ymm9,  %ymm15
        vaddpd  %ymm15, %ymm2,  %ymm2
        vmulpd  %ymm13, %ymm10, %ymm15
        vaddpd  %ymm15, %ymm3,  %ymm3
        vmulpd  %ymm14, %ymm10, %ymm15
        vaddpd  %ymm15, %ymm4,  %ymm4
        vmulpd  %ymm13, %ymm11, %ymm15
        vaddpd  %ymm15, %ymm5,  %ymm5
        vmulpd  %ymm14, %ymm11, %ymm15
        vaddpd  %ymm15, %ymm6,  %ymm6
        vmulpd  %ymm13, %ymm12, %ymm15
        vaddpd  %ymm15, %ymm7,  %ymm7
        vmulpd  %ymm14, %ymm12, %ymm15
        vaddpd  %ymm15, %ymm8,  %ymm8
        add     %rbx, %r12
        add     %rbp, %r11
        dec     %r9
        jnz     .Lrk
.Lrst:
        mov     %rdi, %rax
        sub     %r10, %rax
        imul    %rbx, %rax
        sub     %rax, %r12              # r12 = &B[i0*n + panel]
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r12)           # final: *alpha and store
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, 32(%r12)
        add     %rbx, %r12
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r12)
        vmulpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, 32(%r12)
        add     %rbx, %r12
        vmulpd  %ymm0, %ymm5, %ymm5
        vmovupd %ymm5, (%r12)
        vmulpd  %ymm0, %ymm6, %ymm6
        vmovupd %ymm6, 32(%r12)
        add     %rbx, %r12
        vmulpd  %ymm0, %ymm7, %ymm7
        vmovupd %ymm7, (%r12)
        vmulpd  %ymm0, %ymm8, %ymm8
        vmovupd %ymm8, 32(%r12)
        add     $8, %r13                # next panel
        jmp     .Lrp
.Lrpdn:
        # ---- scalar remainder columns [n8, n) for rows i0..i0+3 ----
        SCRC    %r10
        lea     1(%r10), %rax
        SCRC    %rax
        lea     2(%r10), %rax
        SCRC    %rax
        lea     3(%r10), %rax
        SCRC    %rax

        add     $4, %r10
        jmp     .Lblock

.Ltail:
        mov     %rdi, %rax
        sub     %r10, %rax              # remaining rows (1..3)
        test    %rax, %rax
        je      .Ldone
        vmovapd %ymm0, %ymm15           # scale = alpha (final stores)
        mov     %r10, %r11
        mov     %rdi, %r9
        sub     %r10, %r9
        dec     %r9                     # count = m - i - 1   (0..2)
        call    ROWUPD                  # full panels, final result
        SCRC    %r10                    # scalar remainder, final result
        inc     %r10
        jmp     .Ltail

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

# ---------------------------------------------------------------------
# ROWUPD: over every full 8-column panel of B:
#   row_i += sum_{s=0..count-1} A[(i+1+s)*m + i] * row_{i+1+s}
# then each panel is stored multiplied by ymm15 (1.0 => raw phase-A
# partial, alpha => final result for tail rows).  count <= 3 always.
# In : r11 = row i, r9 = count, ymm15 = scale.
#      rdi=m, rbx=8n, rbp=8m, rcx=B, rdx=A, r8=n8.
# Clobbers rax, r12, r13, ymm1..ymm6.  Preserves r9, r10, ymm0, ymm15.
# ---------------------------------------------------------------------
        .p2align 5
ROWUPD:
        mov     %r11, %r13
        inc     %r13
        imul    %rbp, %r13
        add     %rdx, %r13
        lea     (%r13,%r11,8), %r13     # arow = &A[(i+1)*m + i]  (fixed!)
        mov     %r11, %r12
        inc     %r12
        imul    %rbx, %r12
        add     %rcx, %r12              # bsrc = &B[(i+1)*n]
        mov     %r11, %rax
        imul    %rbx, %rax
        add     %rcx, %rax
        mov     %rax, %r11              # dst  = &B[i*n]   (i consumed)
        mov     %r8, %rax
        shr     $3, %rax                # number of 64-byte panels
        test    %rax, %rax
        je      .Lru_r
.Lru_p:
        vmovupd (%r11), %ymm1           # dst slice 0
        vmovupd 32(%r11), %ymm2         # dst slice 1
        cmp     $1, %r9
        jb      .Lru_s
        vbroadcastsd (%r13), %ymm3      # A[i+1][i]
        vmovupd (%r12), %ymm4
        vmovupd 32(%r12), %ymm5
        vmulpd  %ymm4, %ymm3, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm5, %ymm3, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        cmp     $2, %r9
        jb      .Lru_s
        vbroadcastsd (%r13,%rbp), %ymm3 # A[i+2][i]
        vmovupd (%r12,%rbx), %ymm4
        vmovupd 32(%r12,%rbx), %ymm5
        vmulpd  %ymm4, %ymm3, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm5, %ymm3, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        cmp     $3, %r9
        jb      .Lru_s
        vbroadcastsd (%r13,%rbp,2), %ymm3 # A[i+3][i]
        vmovupd (%r12,%rbx,2), %ymm4
        vmovupd 32(%r12,%rbx,2), %ymm5
        vmulpd  %ymm4, %ymm3, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm5, %ymm3, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
.Lru_s:
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm1, (%r11)
        vmovupd %ymm2, 32(%r11)
        add     $64, %r11               # next panel in dst row
        add     $64, %r12               # next panel in source rows
        dec     %rax
        jnz     .Lru_p
.Lru_r:
        ret

# ---------------------------------------------------------------------
# SCALROW: finalize row i over the scalar remainder columns [n8, n):
#   B[i][n8+j] += sum_{k=i+1..m-1} A[k][i] * B[k][n8+j]   (k ascending)
#   B[i][n8+j] *= alpha
# In : r9 = &B[i*n+n8] (bytes), r11 = &A[(i+1)*m+i] (bytes),
#      r12 = kcount = m-i-1, r13 = jcount = n-n8.
# Clobbers rax, xmm1-xmm3; r14 is pushed/popped.
# ---------------------------------------------------------------------
        .p2align 5
SCALROW:
        push    %r14
        mov     %r9, %r14
        add     %rbx, %r14              # bsrc = &B[(i+1)*n + n8]
        test    %r13, %r13
        je      .Lsr_ret                # no scalar columns: nothing to do
        test    %r12, %r12
        je      .Lsr_scale              # no k terms: only alpha scale
.Lsr_k:
        vmovsd  (%r11), %xmm2           # A[k][i]
        xor     %eax, %eax
.Lsr_j:
        vmovsd  (%r9,%rax,8), %xmm1     # B[i][n8+j]
        vmulsd  (%r14,%rax,8), %xmm2, %xmm3   # A[k][i] * B[k][n8+j]
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%rax,8)
        inc     %rax
        cmp     %r13, %rax
        jb      .Lsr_j
        add     %rbp, %r11              # next k: &A[k+1][i]
        add     %rbx, %r14              # next k: &B[(k+1)*n + n8]
        dec     %r12
        jnz     .Lsr_k
.Lsr_scale:
        xor     %eax, %eax
.Lsr_p:
        vmovsd  (%r9,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%rax,8)
        inc     %rax
        cmp     %r13, %rax
        jb      .Lsr_p
.Lsr_ret:
        pop     %r14
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
