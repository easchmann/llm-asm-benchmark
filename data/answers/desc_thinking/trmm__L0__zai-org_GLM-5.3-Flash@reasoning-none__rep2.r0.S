# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes:  for i in 0..m-1, j in 0..n-1:
#   B[i*n+j] = alpha * ( B[i*n+j] + sum_{k=i+1..m-1} A[k*m+i] * B[k*n+j] )
# i.e. B <- alpha * U * B with unit upper triangular U (U[i][k] = A[k*m+i], k>i),
# using only the strictly lower part of A.  A is read-only, B overwritten.
#
# GNU assembler (AT&T syntax), System V AMD64 Linux.  Uses AVX/AVX2+FMA only.
#
# Register block-tiled design (4 rows x 8 double columns per phase-B tile):
#  - Row blocks of 4 processed top-down; lower rows are never modified before
#    they are read as sources, so original B values are always used.
#  - Phase A (per block): raw vector RMW updates for in-block triangle
#    k in (i, i0+4) over all full 8-column panels of B.
#  - Phase B (per block, per 8-col panel): 4x2 ymm accumulators preloaded from
#    the phase-A partials; steady loop k = i0+4 .. m-1 with one shared source
#    load per k; alpha applied at the single final store per accumulator.
#  - Scalar pass finalizes remainder columns [n8, n) (0..7 wide) per row with
#    the full k range; tail rows (m % 4, k-ranges <= 2) use the vector row
#    kernel over panels plus the scalar remainder pass.

        .section .rodata
        .p2align 5
.Lcon_one:
        .double 1.0, 1.0, 1.0, 1.0

        .text
        .p2align 5
        .globl  trmm
        .type   trmm, @function

# ---------------------------------------------------------------------
# SCRC: set up arguments and call SCALROW for row (-iid-) over columns
# [n8, n) with k in (i, m).  Clobbers rax,r9,r11,r12,r13; keeps the rest.
# ---------------------------------------------------------------------
        .macro  SCRC    iid
        mov     \iid, %rax
        mov     %rax, %r9
        imul    %rbx, %r9               # i*8n
        add     %rcx, %r9               # + B
        lea     (%r9,%r8,8), %r9        # + n8*8 bytes -> &B[i*n + n8]
        mov     %rax, %r11
        inc     %r11                    # i+1
        imul    %rbp, %r11              # (i+1)*8m
        add     %rdx, %r11              # + A
        lea     (%r11,%rax,8), %r11     # &A[i+1][i]
        mov     %rdi, %r12
        sub     %rax, %r12
        dec     %r12                    # kcount = m - i - 1
        mov     %r15, %r13              # jcount = n - n8
        call    SCALROW
        .endm

# ---------------------------------------------------------------------
# ROWUPD: read-modify-write one row i over all full 8-column panels of B.
#   row_i[panel] += sum_{s=0..count-1} A[(i+1+s)*m+i] * row_{i+1+s}[panel]
# then each panel is stored times %ymm15 (1.0 => raw partial for phase A,
# alpha => final result for tail rows).  count <= 3 always.
# In : r11 = i, r9 = count, ymm15 = scale.  Uses rax,r12,r13, ymm1..ymm5.
# ---------------------------------------------------------------------
ROWUPD:
        mov     %r11, %r13
        inc     %r13
        imul    %rbp, %r13              # (i+1)*8m
        add     %rdx, %r13              # + A
        lea     (%r13,%r11,8), %r13     # arow  = &A[i+1][i]
        mov     %r11, %r12
        inc     %r12
        imul    %rbx, %r12              # (i+1)*8n
        add     %rcx, %r12              # bsrc  = &B[(i+1)*n]
        mov     %r11, %rax
        imul    %rbx, %rax              # i*8n
        add     %rcx, %rax
        mov     %rax, %r11              # dst   = &B[i*n]   (i consumed)
        mov     %r8, %rax
        shr     $3, %rax                # number of 8-column panels
        test    %rax, %rax
        je      .Lru_r
.Lru_p:
        movupd  (%r11), %ymm1           # dst slice 0
        movupd  32(%r11), %ymm2         # dst slice 1
        cmp     $1, %r9
        jb      .Lru_s
        vbroadcastsd (%r13), %ymm3      # A[i+1][i]
        movupd  (%r12), %ymm4
        movupd  32(%r12), %ymm5
        vfmadd231pd %ymm4, %ymm3, %ymm1
        vfmadd231pd %ymm5, %ymm3, %ymm2
        cmp     $2, %r9
        jb      .Lru_s
        vbroadcastsd (%r13,%rbp), %ymm3 # A[i+2][i]
        movupd  (%r12,%rbx), %ymm4
        movupd  32(%r12,%rbx), %ymm5
        vfmadd231pd %ymm4, %ymm3, %ymm1
        vfmadd231pd %ymm5, %ymm3, %ymm2
        cmp     $3, %r9
        jb      .Lru_s
        vbroadcastsd (%r13,%rbp,2), %ymm3 # A[i+3][i]
        movupd  (%r12,%rbx,2), %ymm4
        movupd  32(%r12,%rbx,2), %ymm5
        vfmadd231pd %ymm4, %ymm3, %ymm1
        vfmadd231pd %ymm5, %ymm3, %ymm2
.Lru_s:
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        movupd  %ymm1, (%r11)
        movupd  %ymm2, 32(%r11)
        add     $64, %r11               # next panel
        add     $64, %r12
        add     $64, %r13
        dec     %rax
        jnz     .Lru_p
.Lru_r:
        ret

# ---------------------------------------------------------------------
# SCALROW: finalize row i over the scalar remainder columns [n8, n):
#   B[i][n8+j] = alpha*( B[i][n8+j] + sum_{k=i+1..m-1} A[k][i]*B[k][n8+j] )
# In : r9 = &B[i*n+n8] (bytes), r11 = &A[(i+1)*m+i] (bytes),
#      r12 = kcount = m-i-1, r13 = jcount = n-n8.   Uses rax, r14 (saved).
# ---------------------------------------------------------------------
SCALROW:
        push    %r14
        mov     %r9, %r14
        add     %rbx, %r14              # bbase = &B[(i+1)*n + n8]
        test    %r13, %r13
        je      .Lsr
        # dst[j] *= alpha          (b_j -> alpha*b_j)
        xor     %eax, %eax
.Lsp:
        vmovsd  (%r9,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%rax,8)
        inc     %rax
        cmp     %r13, %rax
        jb      .Lsp
        test    %r12, %r12
        je      .Lsr
.Lsk:
        vmovsd  (%r11), %xmm2           # A[k][i]
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * A[k][i]
        xor     %eax, %eax
.Lsj:
        vmovsd  (%r9,%rax,8), %xmm1     # current result B[i][n8+j]
        vfmadd231sd (%r14,%rax,8), %xmm2, %xmm1
        vmovsd  %xmm1, (%r9,%rax,8)
        inc     %rax
        cmp     %r13, %rax
        jb      .Lsj
        add     %rbp, %r11              # next k: &A[k+1][i]
        add     %rbx, %r14              # next k: &B[(k+1)*n + n8]
        dec     %r12
        jnz     .Lsk
.Lsr:
        pop     %r14
        ret

# ---------------------------------------------------------------------
# trmm
# ---------------------------------------------------------------------
trmm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha (all lanes)
        mov     %rsi, %rbx
        shl     $3, %rbx                # rbx = 8*n  (B row stride, bytes)
        mov     %rdi, %rbp
        shl     $3, %rbp                # rbp = 8*m  (A row stride, bytes)
        vmovapd .Lcon_one(%rip), %ymm15 # ymm15 = 1.0 (phase-A raw scale)
        mov     %rsi, %r8
        and     $-8, %r8                # r8 = n8 = n & ~7
        mov     %rsi, %r15
        sub     %r8, %r15               # r15 = jcount = n - n8 (0..7)
        xor     %r10d, %r10d            # r10 = i0 (first row of block)

.Lblock:
        mov     %rdi, %rax
        sub     %r10, %rax              # m - i0
        cmp     $4, %rax
        jl      .Ltail

        # ---------- Phase A: in-block triangle, full panels ----------
        # row i0   receives from rows i0+1, i0+2, i0+3 (raw)
        # row i0+1 receives from rows i0+2, i0+3
        # row i0+2 receives from row  i0+3
        # row i0+3 has an empty range (finalized by phase B)
        mov     %r10, %r11
        mov     $3, %r9
        call    ROWUPD
        lea     1(%r10), %rax
        mov     %rax, %r11
        mov     $2, %r9
        call    ROWUPD
        lea     2(%r10), %rax
        mov     %rax, %r11
        mov     $1, %r9
        call    ROWUPD

        # ---------- Phase B: register-tile (4 rows x 8 cols) ----------
        xor     %r13d, %r13d            # r13 = jb (panel column index)
.Lrp:
        cmp     %r8, %r13
        jae     .Lrpdn
        mov     %r10, %rax
        imul    %rbx, %rax
        add     %rcx, %rax              # + B
        lea     (%rax,%r13,8), %rax     # panel dst base, row i0
        mov     %rax, %r12
        movupd  (%r12), %ymm1           # acc[0][0] <- phase-A partials (raw)
        movupd  32(%r12), %ymm2         # acc[0][1]
        add     %rbx, %r12
        movupd  (%r12), %ymm3           # acc[1][*]
        movupd  32(%r12), %ymm4
        add     %rbx, %r12
        movupd  (%r12), %ymm5           # acc[2][*]
        movupd  32(%r12), %ymm6
        add     %rbx, %r12
        movupd  (%r12), %ymm7           # acc[3][*]
        movupd  32(%r12), %ymm8
        add     %rbx, %r12              # r12 = source slice, row i0+4
        mov     %r10, %rax
        add     $4, %rax
        imul    %rbp, %rax              # (i0+4)*8m
        add     %rdx, %rax              # + A
        lea     (%rax,%r10,8), %r11     # r11 = &A[i0+4][i0]
        mov     %rdi, %r9
        sub     %r10, %r9
        sub     $4, %r9                 # count = m - i0 - 4  (>= 0)
        jle     .Lrst
.Lrk:
        vbroadcastsd    (%r11), %ymm9   # A[k][i0+0]
        vbroadcastsd   8(%r11), %ymm10  # A[k][i0+1]
        vbroadcastsd  16(%r11), %ymm11  # A[k][i0+2]
        vbroadcastsd  24(%r11), %ymm12  # A[k][i0+3]
        movupd  (%r12), %ymm13          # B row k, slice 0 (shared by 4 rows)
        movupd  32(%r12), %ymm14        # B row k, slice 1
        vfmadd231pd %ymm13, %ymm9,  %ymm1
        vfmadd231pd %ymm14, %ymm9,  %ymm2
        vfmadd231pd %ymm13, %ymm10, %ymm3
        vfmadd231pd %ymm14, %ymm10, %ymm4
        vfmadd231pd %ymm13, %ymm11, %ymm5
        vfmadd231pd %ymm14, %ymm11, %ymm6
        vfmadd231pd %ymm13, %ymm12, %ymm7
        vfmadd231pd %ymm14, %ymm12, %ymm8
        add     %rbx, %r12              # next source row slice
        add     %rbp, %r11              # next k
        dec     %r9
        jnz     .Lrk
.Lrst:
        mov     %rdi, %rax
        sub     %r10, %rax              # m - i0
        imul    %rbx, %rax
        sub     %rax, %r12              # r12 = dst base, row i0
        vmulpd  %ymm0, %ymm1, %ymm1     # *= alpha
        vmulpd  %ymm0, %ymm2, %ymm2
        movupd  %ymm1, (%r12)
        movupd  %ymm2, 32(%r12)
        add     %rbx, %r12
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4
        movupd  %ymm3, (%r12)
        movupd  %ymm4, 32(%r12)
        add     %rbx, %r12
        vmulpd  %ymm0, %ymm5, %ymm5
        vmulpd  %ymm0, %ymm6, %ymm6
        movupd  %ymm5, (%r12)
        movupd  %ymm6, 32(%r12)
        add     %rbx, %r12
        vmulpd  %ymm0, %ymm7, %ymm7
        vmulpd  %ymm0, %ymm8, %ymm8
        movupd  %ymm7, (%r12)
        movupd  %ymm8, 32(%r12)
        add     $8, %r13
        jmp     .Lrp
.Lrpdn:
        # -- scalar remainder columns [n8, n) for rows i0..i0+3 --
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
        sub     %r10, %rax              # remaining rows (0..3)
        test    %rax, %rax
        je      .Ldone
        vmovapd %ymm0, %ymm15           # scale = alpha: these stores are final
        mov     %r10, %r11              # i = current tail row
        mov     %rdi, %r9
        sub     %r10, %r9
        dec     %r9                     # count = m - i - 1  (<= 2)
        call    ROWUPD                  # vector panels [0, n8), alpha applied
        SCRC    %r10                    # scalar remainder columns, alpha applied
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
