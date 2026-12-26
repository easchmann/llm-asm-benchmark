#  cg - conjugate gradient on an nx x ny x nz grid (x86-64 / AVX2).
#
#  System V calling convention:
#      %rdi = nx, %rsi = ny, %rdx = nz, %rcx = iters,
#      %r8  = b,  %r9  = x,   8(%rsp) = work (3*nx*ny*nz doubles)
#
#  work layout:     r  = work + 0
#                   p  = work + 8*N
#                   q  = work + 16*N
#
#  Constant registers kept during the whole function:
#      %rbx = nz, %rbp = ny*nz (plane stride), %r15 = N = nx*ny*nz,
#      %r12 = r,  %r13 = p,   %r14 = q,
#      %ymm6 = 6.0 (all lanes),
#      %xmm10 = rr (current residual), %xmm11/%xmm12 = scratch (alpha, beta)
#
#  Stack slots (after prologue, %rsp points at the locals):
#      0  = nx           8  = ny            16 = nz
#     24  = iters        32 = b             40 = x
#     48  = work         56 = ny*nz         64 = N
#     72  = 8*N          80 = p             88 = q
#
#  Every macro below takes a <tag> argument that is pasted into its local
#  labels, so that all expansions are guaranteed to have unique labels.

    .text
    .p2align 4

# -----------------------------------------------------------------------
# RSUB <tag>
#   Subtract the nz-element row pointed to by %rcx from the nz-element
#   row pointed to by %r9.
#   clobbers: %rax, %rsi, %rdi, %ymm0, %ymm1
# -----------------------------------------------------------------------
.macro RSUB tag
    movq    %r9, %rdi
    movq    %rcx, %rsi
    movq    %rbx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lrs_t${tag}
.Lrs_v${tag}:
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .Lrs_v${tag}
.Lrs_t${tag}:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lrs_e${tag}
.Lrs_s${tag}:
    vmovsd  (%rdi), %xmm0
    vmovsd  (%rsi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lrs_s${tag}
.Lrs_e${tag}:
.endm

# -----------------------------------------------------------------------
# DOT <aref>, <bref>, <tag>
#   Compute the dot product of the N vectors in <aref> and <bref>.
#   Result is returned in %xmm0.
#   clobbers: %rax, %rsi, %rdi, %ymm0-5, %ymm7
# -----------------------------------------------------------------------
.macro DOT aref, bref, tag
    movq    \aref, %rsi
    movq    \bref, %rdi
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Ldt_t${tag}
.Ldt_v${tag}:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmovupd (%rdi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rax
    jnz     .Ldt_v${tag}
.Ldt_t${tag}:
    vpxor   %ymm7, %ymm7, %ymm7
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Ldt_e${tag}
.Ldt_s${tag}:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Ldt_s${tag}
.Ldt_e${tag}:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0
.endm

# -----------------------------------------------------------------------
# SUBBD <bref>, <dref>, <tag>
#   <dref>[k] <- <bref>[k] - <dref>[k]   for k = 0 .. N-1
#   clobbers: %rax, %rsi, %rdi, %ymm0-3
# -----------------------------------------------------------------------
.macro SUBBD bref, dref, tag
    movq    \bref, %rsi
    movq    \dref, %rdi
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Lsb_t${tag}
.Lsb_v${tag}:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmovupd 32(%rdi), %ymm3
    vsubpd  %ymm2, %ymm0, %ymm0
    vsubpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rax
    jnz     .Lsb_v${tag}
.Lsb_t${tag}:
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lsb_e${tag}
.Lsb_s${tag}:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lsb_s${tag}
.Lsb_e${tag}:
.endm

# -----------------------------------------------------------------------
# COPY <sref>, <dref>, <tag>
#   <dref>[k] <- <sref>[k]   for k = 0 .. N-1
#   clobbers: %rax, %rsi, %rdi, %ymm0, %ymm1
# -----------------------------------------------------------------------
.macro COPY sref, dref, tag
    movq    \sref, %rsi
    movq    \dref, %rdi
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Lcp_t${tag}
.Lcp_v${tag}:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rax
    jnz     .Lcp_v${tag}
.Lcp_t${tag}:
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lcp_e${tag}
.Lcp_s${tag}:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lcp_s${tag}
.Lcp_e${tag}:
.endm

# -----------------------------------------------------------------------
# AXPY <xref>, <aref>, <axmm>, <tag>
#   <xref>[k] <- <xref>[k] + <axmm>*<aref>[k]   for k = 0 .. N-1
#   <axmm> is an xmm register holding the scalar.
#   clobbers: %rax, %rsi, %rdi, %ymm0-3, %ymm7
# -----------------------------------------------------------------------
.macro AXPY xref, aref, axmm, tag
    movq    \xref, %rdi
    movq    \aref, %rsi
    vbroadcastsd \axmm, %ymm7
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Lax_t${tag}
.Lax_v${tag}:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmovupd 32(%rdi), %ymm3
    vmulpd  %ymm7, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rax
    jnz     .Lax_v${tag}
.Lax_t${tag}:
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lax_e${tag}
.Lax_s${tag}:
    vmovsd  (%rdi), %xmm0
    vmovsd  (%rsi), %xmm1
    vmulsd  \axmm, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lax_s${tag}
.Lax_e${tag}:
.endm

# -----------------------------------------------------------------------
# PUPD <rref>, <pref>, <bxmm>, <tag>
#   <pref>[k] <- <rref>[k] + <bxmm>*<pref>[k]   for k = 0 .. N-1
#   <bxmm> is an xmm register holding the scalar.
#   clobbers: %rax, %rsi, %rdi, %ymm0, %ymm1, %ymm7
# -----------------------------------------------------------------------
.macro PUPD rref, pref, bxmm, tag
    movq    \rref, %rsi
    movq    \pref, %rdi
    vbroadcastsd \bxmm, %ymm7
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Lpu_t${tag}
.Lpu_v${tag}:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    vmovupd 32(%rsi), %ymm0
    vmovupd 32(%rdi), %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 32(%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rax
    jnz     .Lpu_v${tag}
.Lpu_t${tag}:
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lpu_e${tag}
.Lpu_s${tag}:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm0
    vmulsd  \bxmm, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lpu_s${tag}
.Lpu_e${tag}:
.endm

# -----------------------------------------------------------------------
# AMAT <srcref>, <dstref>, <tag>
#   Compute dst <- A(src) on the grid; dst is written in full.
#   Input registers:
#       %rbx = nz, %rbp = ny*nz (plane stride), %r15 = N
#       0(%rsp) = nx, 8(%rsp) = ny
#   Uses %r8/%r9 as the current row pointers, %r10 = i, %r11 = j.
#   Scratch: %rax, %rcx, %rsi, %rdi, %ymm0-3
# -----------------------------------------------------------------------
.macro AMAT srcref, dstref, tag
    movq    \srcref, %r8
    movq    \dstref, %r9
    xorq    %r10, %r10                       # i = 0
.Lam_p${tag}:                                # ----- plane loop -----
    xorq    %r11, %r11                       # j = 0
.Lam_r${tag}:                                # ----- row loop  -----
    # base part : dst[k] = 6*src[k] - src[k-1] - src[k+1]
    cmpq    $1, %rbx
    jne     .Lam_g${tag}
    vmulsd  (%r8), %xmm6, %xmm0              # nz == 1 : only one point
    vmovsd  %xmm0, (%r9)
    jmp     .Lam_n${tag}
.Lam_g${tag}:
    vmulsd  (%r8), %xmm6, %xmm0              # k = 0
    vsubsd  8(%r8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    leaq    (,%rbx,8), %rax                  # k = nz-1
    vmulsd  -8(%r8,%rax), %xmm6, %xmm0
    vsubsd  -16(%r8,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, -8(%r9,%rax)
    leaq    -2(%rbx), %rcx                   # interior: nz-2 elements
    testq   %rcx, %rcx
    jle     .Lam_n${tag}
    leaq    8(%r8), %rsi
    leaq    8(%r9), %rdi
    movq    %rcx, %rax
    shrq    $2, %rax
    andq    $3, %rcx                        # tail count
    testq   %rax, %rax
    jz      .Lam_s${tag}
.Lam_v${tag}:
    vmovupd (%rsi), %ymm0
    vmovupd -8(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm3
    vmulpd  %ymm6, %ymm0, %ymm0
    vsubpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .Lam_v${tag}
.Lam_s${tag}:
    testq   %rcx, %rcx
    jz      .Lam_n${tag}
.Lam_t${tag}:
    vmulsd  (%rsi), %xmm6, %xmm0
    vsubsd  -8(%rsi), %xmm0, %xmm0
    vsubsd  8(%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lam_t${tag}

.Lam_n${tag}:                                # ----- neighbours -----
    testq   %r11, %r11                       # j-1 exists
    jz      .Lam_a${tag}
    leaq    (,%rbx,8), %rcx
    negq    %rcx
    addq    %r8, %rcx
    RSUB    ${tag}jm
.Lam_a${tag}:
    leaq    1(%r11), %rax                    # j+1 exists
    cmpq    8(%rsp), %rax
    jae     .Lam_b${tag}
    leaq    (,%rbx,8), %rcx
    addq    %r8, %rcx
    RSUB    ${tag}jp
.Lam_b${tag}:
    testq   %r10, %r10                       # i-1 exists
    jz      .Lam_c${tag}
    leaq    (,%rbp,8), %rcx
    negq    %rcx
    addq    %r8, %rcx
    RSUB    ${tag}im
.Lam_c${tag}:
    leaq    1(%r10), %rax                    # i+1 exists
    cmpq    0(%rsp), %rax
    jae     .Lam_d${tag}
    leaq    (,%rbp,8), %rcx
    addq    %r8, %rcx
    RSUB    ${tag}ip
.Lam_d${tag}:
    leaq    (,%rbx,8), %rax                  # next row
    addq    %rax, %r8
    addq    %rax, %r9
    incq    %r11
    cmpq    8(%rsp), %r11
    jb      .Lam_r${tag}
    incq    %r10
    cmpq    0(%rsp), %r10
    jb      .Lam_p${tag}
.endm

# -----------------------------------------------------------------------
#   cg()
# -----------------------------------------------------------------------
    .p2align 4
    .globl  cg
    .type   cg, @function
cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp                       # locals (see comment on top)

    movq    %rdi, 0(%rsp)                   # nx
    movq    %rsi, 8(%rsp)                   # ny
    movq    %rdx, 16(%rsp)                  # nz
    movq    %rcx, 24(%rsp)                  # iters
    movq    %r8,  32(%rsp)                  # b
    movq    %r9,  40(%rsp)                  # x
    movq    144(%rsp), %rax                 # work (6 saved regs + 96 + ret)
    movq    %rax, 48(%rsp)

    movq    %rsi, %rcx
    imulq   %rdx, %rcx                      # plane = ny*nz
    movq    %rcx, 56(%rsp)
    imulq   %rdi, %rcx                      # N = nx*ny*nz
    movq    %rcx, 64(%rsp)
    leaq    (,%rcx,8), %rdx                 # N8 = 8*N
    movq    %rdx, 72(%rsp)

    movq    48(%rsp), %r12                  # r = work
    leaq    (%r12,%rdx), %r13               # p = work + N8
    movq    %r13, 80(%rsp)
    leaq    (%r13,%rdx), %r14               # q = work + 2*N8
    movq    %r14, 88(%rsp)

    movq    16(%rsp), %rbx                  # rbx = nz
    movq    56(%rsp), %rbp                  # rbp = plane stride
    movq    64(%rsp), %r15                  # r15 = N

    vbroadcastsd .LC0(%rip), %ymm6          # 6.0 in every lane

    # r <- b - A(x)
    AMAT    40(%rsp), %r12, initx
    SUBBD   32(%rsp), %r12, subb
    COPY    %r12, %r13, copyp               # p <- r
    DOT     %r12, %r12, dot0                # rr <- r.r
    vmovapd %xmm0, %xmm10

    movq    24(%rsp), %rax
    testq   %rax, %rax
    jz      .Ldone

    .p2align 4
.Liter:
    AMAT    %r13, %r14, itery               # q <- A(p)
    DOT     %r13, %r14, dot2                # pq <- p.q
    vdivsd  %xmm0, %xmm10, %xmm11           # alpha <- rr / pq
    AXPY    40(%rsp), %r13, %xmm11, ax1     # x <- x + alpha*p
    vxorpd  %xmm12, %xmm12, %xmm12
    vsubsd  %xmm11, %xmm12, %xmm12          # -alpha
    AXPY    %r12, %r14, %xmm12, ax2         # r <- r - alpha*q
    DOT     %r12, %r12, dot3                # rr_new <- r.r
    vdivsd  %xmm10, %xmm0, %xmm12           # beta <- rr_new / rr
    PUPD    %r12, %r13, %xmm12, pupd        # p <- r + beta*p
    vmovapd %xmm0, %xmm10                   # rr <- rr_new
    decq    24(%rsp)
    jnz     .Liter

.Ldone:
    vmovapd %xmm10, %xmm0                   # return rr
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   cg, .-cg

    .p2align 3
.LC0:
    .double 6.0
