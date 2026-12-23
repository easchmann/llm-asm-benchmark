# trmm.S
#
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   for (i = 0; i < m; i++)
#     for (j = 0; j < n; j++) {
#       for (k = i + 1; k < m; k++)
#         B[i*n + j] += A[k*m + i] * B[k*n + j];
#       B[i*n + j] = alpha * B[i*n + j];
#     }
#
# A: m x m row-major, unit lower triangular (only entries A[k*m+i] with k > i
#    are ever read).  B: m x n row-major, updated in place.
#
# GNU assembler, AT&T syntax, x86-64 System V ABI.  Uses AVX/AVX2 only
# (VEX encodings, no legacy SSE, no FMA, no AVX-512, no external calls).
#
# In-place safety: rows are finalized top-down.  When row i is finished, rows
# k > i still hold their original values, so the update can run in place.
# Rows are handled in blocks of four:
#   phase 1: contributions from k inside the block (shared row-update helper).
#   phase 2: for each 4-wide column chunk the four block rows live in four ymm
#            accumulators; each source row k >= block end is loaded once per
#            chunk and multiplied into all four accumulators; scaled by alpha
#            and stored.  The n % 4 trailing columns use 128-bit/scalar ops.
# The last m % 4 rows go through a plain per-row path.
# Internal helpers preserve rbx/rbp/r9-r15/rdi/rsi; they clobber only
# rax/rcx/rdx/r8 and xmm/ymm0-2 (upper halves cleaned with vzeroupper).

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # m
        mov     %rsi, %r13              # n
        mov     %rdx, %r14              # A
        mov     %rcx, %r15              # B
        vmovapd %xmm0, %xmm6            # alpha (scalar, low element)
        xor     %ebx, %ebx              # i0 = block start row

.Lblock:
        cmp     %r12, %rbx
        jae     .Ldone                  # i0 >= m
        mov     %r12, %rax
        sub     %rbx, %rax
        cmp     $4, %rax
        jl      .Lgtail                 # last 1..3 rows: plain path

        # ================= block rows i0 .. i0+3 =================
        # ---- phase 1: contributions with k inside the block ----
        lea     4(%rbx), %r11           # block end (exclusive)
        mov     %rbx, %rbp              # i = i0
.Lp1i:
        cmp     %r11, %rbp
        jae     .Lp1end
        mov     %rbp, %rax
        imul    %r13, %rax
        shl     $3, %rax
        lea     (%r15,%rax), %rdi       # &B[i][0]
        lea     1(%rbp), %r10           # k = i + 1
.Lp1k:
        cmp     %r11, %r10
        jae     .Lp1kend
        mov     %r10, %rax
        imul    %r12, %rax
        shl     $3, %rax
        add     %r14, %rax              # &A[k][0]
        vmovsd  (%rax,%rbp,8), %xmm1    # s = A[k][i]
        mov     %r10, %rax
        imul    %r13, %rax
        shl     $3, %rax
        lea     (%r15,%rax), %rsi       # &B[k][0]
        call    .Lrowupd                # B[i] += s * B[k]
        inc     %r10
        jmp     .Lp1k
.Lp1kend:
        inc     %rbp
        jmp     .Lp1i
.Lp1end:

        # ---- phase 2: contributions with k >= block end ----
        vbroadcastsd %xmm6, %ymm15      # alpha in all lanes
        mov     %r13, %rsi
        shl     $3, %rsi                # B row stride in bytes
        mov     %rbx, %rax
        imul    %r13, %rax
        shl     $3, %rax
        lea     (%r15,%rax), %r8        # &B[i0][0]
        lea     (%r8,%rsi), %r9         # &B[i0+1][0]
        lea     (%r9,%rsi), %r10        # &B[i0+2][0]
        lea     (%r10,%rsi), %r11       # &B[i0+3][0]
        mov     %r13, %rdi
        shr     $2, %rdi                # number of 4-column chunks
        mov     %r12, %rax
        imul    %r13, %rax
        shl     $3, %rax
        add     %r15, %rax              # &B[m][0]  (k-loop limit)
        test    %rdi, %rdi
        jz      .Lp2rem
        xor     %ebp, %ebp              # chunk byte offset
.Lp2chunk:
        vmovupd (%r8,%rbp), %ymm8       # accumulator for row i0
        vmovupd (%r9,%rbp), %ymm9       #   row i0+1
        vmovupd (%r10,%rbp), %ymm10     #   row i0+2
        vmovupd (%r11,%rbp), %ymm11     #   row i0+3
        mov     %rbx, %rdx
        add     $4, %rdx
        imul    %r13, %rdx
        shl     $3, %rdx
        add     %r15, %rdx              # &B[i0+4][0]  (source row k)
        mov     %rbx, %rcx
        add     $4, %rcx
        imul    %r12, %rcx
        shl     $3, %rcx
        add     %r14, %rcx
        lea     (%rcx,%rbx,8), %rcx     # &A[i0+4][i0]
.Lp2k:
        cmp     %rax, %rdx
        jae     .Lp2kend
        vmovupd (%rdx,%rbp), %ymm12     # B[k][j..j+3]
        vbroadcastsd (%rcx), %ymm13
        vmulpd  %ymm13, %ymm12, %ymm14
        vaddpd  %ymm14, %ymm8, %ymm8
        vbroadcastsd 8(%rcx), %ymm13
        vmulpd  %ymm13, %ymm12, %ymm14
        vaddpd  %ymm14, %ymm9, %ymm9
        vbroadcastsd 16(%rcx), %ymm13
        vmulpd  %ymm13, %ymm12, %ymm14
        vaddpd  %ymm14, %ymm10, %ymm10
        vbroadcastsd 24(%rcx), %ymm13
        vmulpd  %ymm13, %ymm12, %ymm14
        vaddpd  %ymm14, %ymm11, %ymm11
        add     %rsi, %rdx              # next B row
        lea     (%rcx,%r12,8), %rcx     # next A row
        jmp     .Lp2k
.Lp2kend:
        vmulpd  %ymm15, %ymm8, %ymm8    # B[i][j..j+3] = alpha * acc
        vmulpd  %ymm15, %ymm9, %ymm9
        vmulpd  %ymm15, %ymm10, %ymm10
        vmulpd  %ymm15, %ymm11, %ymm11
        vmovupd %ymm8, (%r8,%rbp)
        vmovupd %ymm9, (%r9,%rbp)
        vmovupd %ymm10, (%r10,%rbp)
        vmovupd %ymm11, (%r11,%rbp)
        add     $32, %rbp
        dec     %rdi
        jnz     .Lp2chunk

        # ---- n % 4 trailing columns of the four block rows ----
.Lp2rem:
        lea     4(%rbx), %r11           # block end again (r11 was reused above)
        mov     %r13, %r8
        and     $-4, %r8
        shl     $3, %r8                 # byte offset of first trailing column
        mov     %r13, %r10
        and     $3, %r10                # number of trailing columns (1..3)
        jz      .Lp2done
        vbroadcastsd %xmm6, %ymm4       # [alpha, alpha]
        xor     %ebp, %ebp              # i - i0 (0..3)
.Lri:
        mov     %rbx, %rax
        add     %rbp, %rax
        imul    %r13, %rax
        shl     $3, %rax
        lea     (%r15,%rax), %rdi       # &B[i0+i][0]
        mov     %r11, %r9               # k = i0 + 4
.Lrk:
        cmp     %r12, %r9
        jae     .Lrkend
        mov     %r9, %rax
        imul    %r12, %rax
        shl     $3, %rax
        lea     (%r14,%rax), %rdx       # &A[k][0]
        lea     (%rbx,%rbp), %rax
        vmovsd  (%rdx,%rax,8), %xmm1    # s = A[k][i0+i]
        vbroadcastsd %xmm1, %ymm3       # [s, s]
        mov     %r9, %rax
        imul    %r13, %rax
        shl     $3, %rax
        lea     (%r15,%rax), %rsi       # &B[k][0]
        lea     (%rsi,%r8), %rax        # walk source (trailing columns)
        lea     (%rdi,%r8), %rdx        # walk destination
        cmp     $2, %r10
        jb      .Lrmul0
        vmovupd (%rax), %xmm0
        vmulpd  %xmm3, %xmm0, %xmm0
        vmovupd (%rdx), %xmm2
        vaddpd  %xmm0, %xmm2, %xmm2     # update 2 trailing columns
        vmovupd %xmm2, (%rdx)
        add     $16, %rax
        add     $16, %rdx
.Lrmul0:
        test    $1, %r10
        jz      .Lrknext
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rdx), %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2     # update 1 trailing column
        vmovsd  %xmm2, (%rdx)
.Lrknext:
        inc     %r9
        jmp     .Lrk
.Lrkend:
        lea     (%rdi,%r8), %rax        # trailing columns of this row
        cmp     $2, %r10
        jb      .LrmulA
        vmovupd (%rax), %xmm0
        vmulpd  %xmm4, %xmm0, %xmm0     # *= alpha (2 columns)
        vmovupd %xmm0, (%rax)
        add     $16, %rax
.LrmulA:
        test    $1, %r10
        jz      .Lridone
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0     # *= alpha (1 column)
        vmovsd  %xmm0, (%rax)
.Lridone:
        inc     %rbp
        cmp     $4, %rbp
        jb      .Lri
.Lp2done:
        add     $4, %rbx
        jmp     .Lblock

        # ================= plain path: last 1..3 rows =================
.Lgtail:
        mov     %rbx, %rbp              # i
.Lgi:
        cmp     %r12, %rbp
        jae     .Ldone
        mov     %rbp, %rax
        imul    %r13, %rax
        shl     $3, %rax
        lea     (%r15,%rax), %rdi       # &B[i][0]
        lea     1(%rbp), %r10           # k = i + 1
.Lgk:
        cmp     %r12, %r10
        jae     .Lgkend
        mov     %r10, %rax
        imul    %r12, %rax
        shl     $3, %rax
        add     %r14, %rax              # &A[k][0]
        vmovsd  (%rax,%rbp,8), %xmm1    # s = A[k][i]
        mov     %r10, %rax
        imul    %r13, %rax
        shl     $3, %rax
        lea     (%r15,%rax), %rsi       # &B[k][0]
        call    .Lrowupd                # B[i] += s * B[k]
        inc     %r10
        jmp     .Lgk
.Lgkend:
        vmovapd %xmm6, %xmm1            # alpha
        call    .Lscale                 # B[i] *= alpha (whole row)
        inc     %rbp
        jmp     .Lgi

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        # ---- helper: dest row (rdi) += s (xmm1 low elem) * src row (rsi) ----
        # covers all n elements; clobbers rax/rcx/rdx/r8, xmm/ymm0-2
.Lrowupd:
        vbroadcastsd %xmm1, %ymm2       # [s,s,s,s]
        mov     %rdi, %rax
        mov     %rsi, %rdx
        mov     %r13, %rcx
        shr     $2, %rcx
        mov     %r13, %r8
        and     $3, %r8
        test    %rcx, %rcx
        jz      .Lru2
.Lru4:
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rax), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        add     $32, %rax
        add     $32, %rdx
        dec     %rcx
        jnz     .Lru4
.Lru2:
        cmp     $2, %r8
        jb      .Lru1
        vmovupd (%rdx), %xmm0
        vmulpd  %xmm2, %xmm0, %xmm0
        vmovupd (%rax), %xmm1
        vaddpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rax)
        add     $16, %rax
        add     $16, %rdx
.Lru1:
        test    $1, %r8
        jz      .Lrud
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%rax), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
.Lrud:
        vzeroupper
        ret

        # ---- helper: row (rdi) *= alpha (xmm1 low elem), all n elements ----
        # clobbers rax/rcx/rdx/r8, xmm/ymm0-2
.Lscale:
        vbroadcastsd %xmm1, %ymm2
        mov     %rdi, %rax
        mov     %r13, %rcx
        shr     $2, %rcx
        mov     %r13, %r8
        and     $3, %r8
        test    %rcx, %rcx
        jz      .Lsc2
.Lsc4:
        vmovupd (%rax), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        add     $32, %rax
        dec     %rcx
        jnz     .Lsc4
.Lsc2:
        cmp     $2, %r8
        jb      .Lsc1
        vmovupd (%rax), %xmm0
        vmulpd  %xmm2, %xmm0, %xmm0
        vmovupd %xmm0, (%rax)
        add     $16, %rax
.Lsc1:
        test    $1, %r8
        jz      .Lscd
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
.Lscd:
        vzeroupper
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
