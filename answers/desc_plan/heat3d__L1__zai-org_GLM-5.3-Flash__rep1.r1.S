# =============================================================================
# heat3d -- 3D 7-point heat stencil, AVX (256-bit, no AVX-512)
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI
#
# void heat3d(long tsteps, long n, double *A, double *B)
#   %rdi = tsteps (>=1), %rsi = n (>=3), %rdx = A, %rcx = B
#
# Element (i,j,k) lives at offset (i*n + j)*n + k.  Interior points
# 1 <= i,j,k <= n-2 are updated with
#     B <- A + 0.125*((A[i+1]-2A +A[i-1]) + (A[j+1]-2A +A[j-1])
#                     + (A[k+1]-2A +A[k-1]))
# evaluated axis by axis (i, then j, then k).  Boundaries of both
# arrays are never written.  Each timestep: A->B first, then B->A.
#
# NOTE (bug fix vs. previous version): the i-axis neighbor anchors
# %r10/%r11 must track j (they are anchor +/- i-stride for the CURRENT
# j), so they are recomputed at every j-advance, not just per row.
# =============================================================================

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align  8
.LC125:
    .double 0.125
    .text

# ----------------------------------------------------------------------------
# PHASE: one full stencil pass.  Source array base = %rbp, dest base = %r12.
# The macro is instantiated twice per timestep; %rbp/%r12 are swapped in
# between, so the same code performs A->B and then B->A.
#
# Register roles in a phase:
#   %r15 = m = n-2 (interior indices per axis)
#   %r13 = j-stride in bytes = 8n     %r14 = i-stride in bytes = 8*n*n
#   %rdx = source anchor, element (i, j, 0)
#   %rsi = destination anchor, same (i, j)
#   %r8  = source anchor - jstr  (i, j-1, 0)
#   %r9  = source anchor + jstr  (i, j+1, 0)
#   %r10 = source anchor - istr  (i-1, j, 0)
#   %r11 = source anchor + istr  (i+1, j, 0)
#   %rax = byte offset of current k inside the row (starts at 8)
#   %rcx = j-counter along the row
# Stack slots: (%rsp)=rows left, 8(%rsp)=vecEnd, 16(%rsp)=tailEnd
# ----------------------------------------------------------------------------
.macro PHASE
    # anchors at element (1,1,0) of source and destination
    lea    (%rbp,%r14), %rdx
    add    %r13, %rdx
    lea    (%r12,%r14), %rsi
    add    %r13, %rsi
    mov    %rdx, %r8
    sub    %r13, %r8              # (i, j-1, 0)
    mov    %rdx, %r9
    add    %r13, %r9              # (i, j+1, 0)
    mov    %rdx, %r10
    sub    %r14, %r10             # (i-1, j, 0)
    mov    %rdx, %r11
    add    %r14, %r11             # (i+1, j, 0)
    mov    %r15, (%rsp)           # rows remaining = m

.Lrow\@:
    mov    %r15, %rcx             # j counter = m
.Lj\@:
    mov    $8, %rax               # byte offset of first interior k

.Lvtop\@:                          # ---- 4-wide AVX groups: k = 4g+1..4g+4
    cmp    8(%rsp), %rax          # while (%rax < vecEnd)
    jae    .Lsltop\@
    vmovupd (%rdx,%rax), %ymm1       # c
    vaddpd %ymm1, %ymm1, %ymm2       # 2c (exact)
    vmovupd (%r11,%rax), %ymm3       # A[i+1][j][k]
    vsubpd %ymm2, %ymm3, %ymm3
    vaddpd (%r10,%rax), %ymm3, %ymm3 # + A[i-1][j][k]
    vmulpd %ymm0, %ymm3, %ymm3       # *0.125  -> d_i
    vaddpd %ymm3, %ymm1, %ymm4       # acc = c + d_i
    vmovupd (%r9,%rax), %ymm3        # A[i][j+1][k]
    vsubpd %ymm2, %ymm3, %ymm3
    vaddpd (%r8,%rax), %ymm3, %ymm3  # + A[i][j-1][k]
    vmulpd %ymm0, %ymm3, %ymm3       # -> d_j
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd 8(%rdx,%rax), %ymm3      # A[i][j][k+1]
    vsubpd %ymm2, %ymm3, %ymm3
    vaddpd -8(%rdx,%rax), %ymm3, %ymm3 # + A[i][j][k-1]
    vmulpd %ymm0, %ymm3, %ymm3       # -> d_k
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rax)
    add    $32, %rax
    jmp    .Lvtop\@

.Lsltop\@:                         # ---- scalar tail: k = 4*nv+1 .. m
    cmp    16(%rsp), %rax         # while (%rax <= 8*m)
    ja     .Ljend\@
    vmovsd (%rdx,%rax), %xmm1        # c
    vaddsd %xmm1, %xmm1, %xmm2       # 2c
    vmovsd (%r11,%rax), %xmm3        # A[i+1][j][k]
    vsubsd %xmm2, %xmm3, %xmm3
    vaddsd (%r10,%rax), %xmm3, %xmm3 # + A[i-1][j][k]
    vmulsd %xmm0, %xmm3, %xmm3       # low lane of %xmm0 = 0.125
    vaddsd %xmm3, %xmm1, %xmm4       # acc = c + d_i
    vmovsd (%r9,%rax), %xmm3         # A[i][j+1][k]
    vsubsd %xmm2, %xmm3, %xmm3
    vaddsd (%r8,%rax), %xmm3, %xmm3  # + A[i][j-1][k]
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd 8(%rdx,%rax), %xmm3       # A[i][j][k+1]
    vsubsd %xmm2, %xmm3, %xmm3
    vaddsd -8(%rdx,%rax), %xmm3, %xmm3 # + A[i][j][k-1]
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rsi,%rax)
    add    $8, %rax
    jmp    .Lsltop\@

.Ljend\@:
    # advance anchors to next j; ALL four neighbor anchors must track
    # the new source anchor (bug fix: %r10/%r11 advance with j too)
    mov    %rdx, %r8               # old anchor becomes (i, j-1, 0)
    add    %r13, %rdx              # new anchor (i, j+1, 0)
    mov    %rdx, %r9
    add    %r13, %r9               # (i, j+2, 0)
    mov    %rdx, %r10
    sub    %r14, %r10              # (i-1, j+1, 0)
    mov    %rdx, %r11
    add    %r14, %r11              # (i+1, j+1, 0)
    add    %r13, %rsi
    dec    %rcx
    jnz    .Lj\@

.Lrowend\@:
    # after the last advance %rdx/%rsi sit m jstrides past their row
    # start; += i-stride, -= m*j-stride leaves them at (i+1, 1, 0)
    mov    %r15, %rax
    imul   %r13, %rax             # m * jstr
    add    %r14, %rdx
    sub    %rax, %rdx
    add    %r14, %rsi
    sub    %rax, %rsi
    mov    %rdx, %r8
    sub    %r13, %r8
    mov    %rdx, %r9
    add    %r13, %r9
    mov    %rdx, %r10
    sub    %r14, %r10
    mov    %rdx, %r11
    add    %r14, %r11
    decq   (%rsp)
    jnz    .Lrow\@
.endm

heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $24, %rsp               # (%rsp)=rows left, 8(%rsp)=vecEnd, 16(%rsp)=tailEnd

    mov    %rsi, %rbx              # n
    mov    %rdx, %rbp              # A
    mov    %rcx, %r12              # B
    mov    %rbx, %r13
    shl    $3, %r13                # j-stride = 8n
    mov    %r13, %rax
    imul   %rbx, %rax
    mov    %rax, %r14              # i-stride = 8*n*n
    lea    -2(%rbx), %r15          # m = n - 2
    test   %r15, %r15
    jle    .Ldone                  # defensive: n <= 2 -> nothing interior, done

    # vecEnd  = 32*(m/4) + 8   (end offset of vector k-groups)
    # tailEnd = 8*m            (end offset of interior k)
    mov    %r15, %rax
    shr    $2, %rax
    shl    $5, %rax
    add    $8, %rax
    mov    %rax, 8(%rsp)
    mov    %r15, %rax
    shl    $3, %rax
    mov    %rax, 16(%rsp)

    vbroadcastsd .LC125(%rip), %ymm0   # 0.125 in all lanes (low lane = scalar)

.Ltime:
    PHASE                          # A -> B
    xchg   %rbp, %r12
    PHASE                          # B -> A
    xchg   %rbp, %r12
    dec    %rdi
    jnz    .Ltime

.Ldone:
    vzeroupper
    add    $24, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size heat3d, .-heat3d
