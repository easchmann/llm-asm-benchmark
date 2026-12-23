# ============================================================================
#  cg - conjugate gradient for an nx x ny x nz grid   (x86-64, AVX2, AT&T)
#
#  System V AMD64 calling convention
#      %rdi = nx, %rsi = ny, %rdx = nz, %rcx = iters,
#      %r8  = b,   %r9  = x,   8(%rsp) = work (3*N doubles, N = nx*ny*nz)
#
#  work layout:
#      r = work + 0
#      p = work + 8*N
#      q = work + 16*N
#
#  Registers kept during the whole function
#      %rbx  = nz
#      %rbp  = ny*nz                 (plane stride in elements)
#      %r15  = N = nx*ny*nz
#      %r12  = r,  %r13 = p,  %r14 = q
#      %ymm6 = 6.0 broadcast to all lanes
#      %xmm10 = rr (current residual norm squared)
#
#  Stack slots (%rsp after the prologue):
#      0 = nx          8 = ny         16 = nz        24 = iters
#     32 = b          40 = x          48 = work      56 = ny*nz
#     64 = N          72 = 8*N        80 = p         88 = q
#
#  Macro local labels use the special symbol \@ so that every macro
#  expansion gets unique labels.
# ============================================================================

    .text

# ---------------------------------------------------------------------------
# RSUB <dummy>
#   row at %r9  <-  row at %r9  -  row at %rcx       (nz doubles each)
#   clobbers: %rax, %rsi, %rdi, %ymm0, %ymm1
# ---------------------------------------------------------------------------
    .macro  RSUB dummy
    movq    %r9, %rdi
    movq    %rcx, %rsi
    movq    %rbx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lrs_tail\@
.Lrs_vec\@:
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .Lrs_vec\@
.Lrs_tail\@:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lrs_end\@
.Lrs_sca\@:
    vmovsd  (%rdi), %xmm0
    vmovsd  (%rsi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lrs_sca\@
.Lrs_end\@:
    .endm

# ---------------------------------------------------------------------------
# DOT <aref>, <bref>
#   %xmm0 <- sum over k of <aref>[k] * <bref>[k]
#   clobbers: %rax, %rsi, %rdi, %ymm0-5, %ymm7
# ---------------------------------------------------------------------------
    .macro  DOT aref, bref
    movq    \aref, %rsi
    movq    \bref, %rdi
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Ldt_tail\@
.Ldt_vec\@:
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
    jnz     .Ldt_vec\@
.Ldt_tail\@:
    vpxor   %ymm7, %ymm7, %ymm7
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Ldt_red\@
.Ldt_sca\@:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Ldt_sca\@
.Ldt_red\@:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0
    .endm

# ---------------------------------------------------------------------------
# SUBBD <bref>, <dref>
#   <dref>[k] <- <bref>[k] - <dref>[k]
#   clobbers: %rax, %rsi, %rdi, %ymm0-3
# ---------------------------------------------------------------------------
    .macro  SUBBD bref, dref
    movq    \bref, %rsi
    movq    \dref, %rdi
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Lsb_tail\@
.Lsb_vec\@:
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
    jnz     .Lsb_vec\@
.Lsb_tail\@:
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lsb_end\@
.Lsb_sca\@:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lsb_sca\@
.Lsb_end\@:
    .endm

# ---------------------------------------------------------------------------
# COPY <sref>, <dref>
#   <dref>[k] <- <sref>[k]
#   clobbers: %rax, %rsi, %rdi, %ymm0, %ymm1
# ---------------------------------------------------------------------------
    .macro  COPY sref, dref
    movq    \sref, %rsi
    movq    \dref, %rdi
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Lcp_tail\@
.Lcp_vec\@:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rax
    jnz     .Lcp_vec\@
.Lcp_tail\@:
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lcp_end\@
.Lcp_sca\@:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lcp_sca\@
.Lcp_end\@:
    .endm

# ---------------------------------------------------------------------------
# AXPY <xref>, <aref>, <ascl>
#   <xref>[k] <- <xref>[k] + <ascl> * <aref>[k]
#   <ascl> is an xmm register holding the scalar.
#   clobbers: %rax, %rsi, %rdi, %ymm0-3, %ymm7
# ---------------------------------------------------------------------------
    .macro  AXPY xref, aref, ascl
    movq    \xref, %rdi
    movq    \aref, %rsi
    vbroadcastsd \ascl, %ymm7
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Lax_tail\@
.Lax_vec\@:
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
    jnz     .Lax_vec\@
.Lax_tail\@:
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lax_end\@
.Lax_sca\@:
    vmovsd  (%rdi), %xmm0
    vmovsd  (%rsi), %xmm1
    vmulsd  \ascl, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lax_sca\@
.Lax_end\@:
    .endm

# ---------------------------------------------------------------------------
# PUPD <rref>, <pref>, <bscl>
#   <pref>[k] <- <rref>[k] + <bscl> * <pref>[k]
#   <bscl> is an xmm register holding the scalar.
#   clobbers: %rax, %rsi, %rdi, %ymm0, %ymm1, %ymm7
# ---------------------------------------------------------------------------
    .macro  PUPD rref, pref, bscl
    movq    \rref, %rsi
    movq    \pref, %rdi
    vbroadcastsd \bscl, %ymm7
    movq    %r15, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .Lpu_tail\@
.Lpu_vec\@:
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
    jnz     .Lpu_vec\@
.Lpu_tail\@:
    movq    %r15, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lpu_end\@
.Lpu_sca\@:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm0
    vmulsd  \bscl, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lpu_sca\@
.Lpu_end\@:
    .endm

# ---------------------------------------------------------------------------
# AMAT <srcref>, <dstref>
#   <dstref> <- A(<srcref>) over the whole grid (dst is written in full).
#   Needs: %rbx = nz, %rbp = ny*nz, 0(%rsp) = nx, 8(%rsp) = ny
#   clobbers: %rax, %rcx, %rsi, %rdi, %r8-r11, %ymm0-3
# ---------------------------------------------------------------------------
    .macro  AMAT srcref, dstref
    movq    \srcref, %r8
    movq    \dstref, %r9
    xorq    %r10, %r10
.Lam_plane\@:
    xorq    %r11, %r11
.Lam_row\@:
    # ---- z direction : dst[k] = 6*src[k] - src[k-1] - src[k+1] ----
    cmpq    $1, %rbx
    jne     .Lam_gen\@
    vmulsd  (%r8), %xmm6, %xmm0
    vmovsd  %xmm0, (%r9)
    jmp     .Lam_nbr\@
.Lam_gen\@:
    vmulsd  (%r8), %xmm6, %xmm0              # k = 0
    vsubsd  8(%r8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    leaq    (,%rbx,8), %rax                  # k = nz-1
    vmulsd  -8(%r8,%rax), %xmm6, %xmm0
    vsubsd  -16(%r8,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, -8(%r9,%rax)
    leaq    -2(%rbx), %rcx                   # interior: nz-2 points
    testq   %rcx, %rcx
    jle     .Lam_nbr\@
    leaq    8(%r8), %rsi
    leaq    8(%r9), %rdi
    movq    %rcx, %rax
    andq    $3, %rcx
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lam_tail\@
.Lam_vec\@:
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
    jnz     .Lam_vec\@
.Lam_tail\@:
    testq   %rcx, %rcx
    jz      .Lam_nbr\@
.Lam_sca\@:
    vmulsd  (%rsi), %xmm6, %xmm0
    vsubsd  -8(%rsi), %xmm0, %xmm0
    vsubsd  8(%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lam_sca\@

.Lam_nbr\@:
    # ---- y neighbour j-1 ----
    testq   %r11, %r11
    jz      .Lam_ym\@
    leaq    (,%rbx,8), %rcx
    negq    %rcx
    addq    %r8, %rcx
    RSUB    0
.Lam_ym\@:
    # ---- y neighbour j+1 ----
    leaq    1(%r11), %rax
    cmpq    8(%rsp), %rax
    jae     .Lam_xp\@
    leaq    (,%rbx,8), %rcx
    addq    %r8, %rcx
    RSUB    0
.Lam_xp\@:
    # ---- x neighbour i-1 ----
    testq   %r10, %r10
    jz      .Lam_xd\@
    leaq    (,%rbp,8), %rcx
    negq    %rcx
    addq    %r8, %rcx
    RSUB    0
.Lam_xd\@:
    # ---- x neighbour i+1 ----
    leaq    1(%r10), %rax
    cmpq    0(%rsp), %rax
    jae     .Lam_next\@
    leaq    (,%rbp,8), %rcx
    addq    %r8, %rcx
    RSUB    0
.Lam_next\@:
    leaq    (,%rbx,8), %rax
    addq    %rax, %r8
    addq    %rax, %r9
    incq    %r11
    cmpq    8(%rsp), %r11
    jb      .Lam_row\@
    incq    %r10
    cmpq    0(%rsp), %r10
    jb      .Lam_plane\@
    .endm

# ============================================================================
#   cg()
# ============================================================================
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
    subq    $96, %rsp

    movq    %rdi, 0(%rsp)                    # nx
    movq    %rsi, 8(%rsp)                    # ny
    movq    %rdx, 16(%rsp)                   # nz
    movq    %rcx, 24(%rsp)                   # iters
    movq    %r8,  32(%rsp)                   # b
    movq    %r9,  40(%rsp)                   # x
    movq    152(%rsp), %rax                  # work (7th argument)
    movq    %rax, 48(%rsp)

    movq    %rsi, %rax
    imulq   %rdx, %rax                       # ny*nz
    movq    %rax, 56(%rsp)
    imulq   %rdi, %rax                       # N
    movq    %rax, 64(%rsp)
    leaq    (,%rax,8), %rdx                  # 8*N
    movq    %rdx, 72(%rsp)

    movq    48(%rsp), %r12                   # r = work
    leaq    (%r12,%rdx), %r13                # p = work + 8*N
    movq    %r13, 80(%rsp)
    leaq    (%r13,%rdx), %r14                # q = work + 16*N
    movq    %r14, 88(%rsp)

    movq    16(%rsp), %rbx                   # rbx = nz
    movq    56(%rsp), %rbp                   # rbp = ny*nz
    movq    64(%rsp), %r15                   # r15 = N

    vbroadcastsd .LC0(%rip), %ymm6           # 6.0 in all lanes

    # ---- r = b - A(x) ---------------------------------------------
    AMAT    40(%rsp), %r12                   # r <- A(x)
    SUBBD   32(%rsp), %r12                   # r <- b - r
    COPY    %r12, %r13                       # p <- r
    DOT     %r12, %r12                       # rr <- r . r
    vmovapd %xmm0, %xmm10

    movq    24(%rsp), %rax
    testq   %rax, %rax
    jz      .Ldone

    .p2align 4
.Liter:
    AMAT    %r13, %r14                       # q <- A(p)
    DOT     %r13, %r14                       # p . q
    vdivsd  %xmm0, %xmm10, %xmm11            # alpha = rr / (p.q)
    AXPY    40(%rsp), %r13, %xmm11           # x <- x + alpha*p
    vxorpd  %xmm12, %xmm12, %xmm12
    vsubsd  %xmm11, %xmm12, %xmm12           # -alpha
    AXPY    %r12, %r14, %xmm12               # r <- r - alpha*q
    DOT     %r12, %r12                       # rr_new <- r . r
    vdivsd  %xmm10, %xmm0, %xmm12            # beta = rr_new / rr
    vmovapd %xmm0, %xmm10                    # rr <- rr_new
    PUPD    %r12, %r13, %xmm12               # p <- r + beta*p
    decq    24(%rsp)
    jnz     .Liter

.Ldone:
    vmovapd %xmm10, %xmm0                    # return rr
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   cg, .-cg

    .section .rodata
    .p2align 3
.LC0:
    .double 6.0
