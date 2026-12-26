# =============================================================================
#  cg : Newton-free conjugate-gradient for the 7-point Dirichlet Laplacian
#
#  double cg(long nx, long ny, long nz, long iters,
#            const double *b, double *x, double *work);
#
#  Grid layout:  index(i,j,k) = (i*ny + j)*nz + k
#  work[0 .. N)        -> r
#  work[N .. 2N)       -> p
#  work[2N .. 3N)      -> A*p   (also used as temp for A*x at start)
#
#  GNU as, AT&T syntax, x86-64, System V ABI, AVX (no AVX-512), no calls.
# =============================================================================

        .file   "cg.s"
        .text

# ---------------------------------------------------------------------------
#  DOT pa, pb, res   :  res = sum_i pa[i]*pb[i]     (result in XMMDST)
# ---------------------------------------------------------------------------
        .macro  DOT pa, pb, res
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm10, %ymm10, %ymm10
        movq    -16(%rbp), %rdx
        xorq    %rax, %rax
0:
        movq    %rdx, %rcx
        subq    %rax, %rcx
        cmpq    $8, %rcx
        jb      1f
        vmovupd (\pa,%rax,8), %ymm2
        vmovupd (\pb,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(\pa,%rax,8), %ymm2
        vmovupd 32(\pb,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $8, %rax
        jmp     0b
1:
        cmpq    $4, %rcx
        jb      2f
        vmovupd (\pa,%rax,8), %ymm2
        vmovupd (\pb,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax
        jmp     0b
2:
        testq   %rcx, %rcx
        jz      3f
4:
        vmovsd  (\pa,%rax,8), %xmm2
        vmulsd  (\pb,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm10, %xmm10
        incq    %rax
        decq    %rcx
        jnz     4b
3:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm10, %xmm0, \res
        .endm

# ---------------------------------------------------------------------------
#  XAY xp, pp, amem  :  xp[i] += (*amem) * pp[i]
# ---------------------------------------------------------------------------
        .macro  XAY xp, pp, amem
        vbroadcastsd \amem, %ymm3
        movq    -16(%rbp), %rdx
        xorq    %rax, %rax
0:
        movq    %rdx, %rcx
        subq    %rax, %rcx
        cmpq    $8, %rcx
        jb      1f
        vmovupd (\pp,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd (\xp,%rax,8), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (\xp,%rax,8)
        vmovupd 32(\pp,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(\xp,%rax,8), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, 32(\xp,%rax,8)
        addq    $8, %rax
        jmp     0b
1:
        cmpq    $4, %rcx
        jb      2f
        vmovupd (\pp,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd (\xp,%rax,8), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (\xp,%rax,8)
        addq    $4, %rax
        jmp     0b
2:
        testq   %rcx, %rcx
        jz      3f
4:
        vmovsd  (\pp,%rax,8), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vaddsd  (\xp,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (\xp,%rax,8)
        incq    %rax
        decq    %rcx
        jnz     4b
3:
        .endm

# ---------------------------------------------------------------------------
#  YSUB y, z, amem   :  y[i] -= (*amem) * z[i]
# ---------------------------------------------------------------------------
        .macro  YSUB y, z, amem
        vbroadcastsd \amem, %ymm3
        movq    -16(%rbp), %rdx
        xorq    %rax, %rax
0:
        movq    %rdx, %rcx
        subq    %rax, %rcx
        cmpq    $8, %rcx
        jb      1f
        vmovupd (\z,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd (\y,%rax,8), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (\y,%rax,8)
        vmovupd 32(\z,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(\y,%rax,8), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, 32(\y,%rax,8)
        addq    $8, %rax
        jmp     0b
1:
        cmpq    $4, %rcx
        jb      2f
        vmovupd (\z,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd (\y,%rax,8), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (\y,%rax,8)
        addq    $4, %rax
        jmp     0b
2:
        testq   %rcx, %rcx
        jz      3f
4:
        vmovsd  (\z,%rax,8), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (\y,%rax,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (\y,%rax,8)
        incq    %rax
        decq    %rcx
        jnz     4b
3:
        .endm

# ---------------------------------------------------------------------------
#  PXB p, r, bmem    :  p[i] = r[i] + (*bmem) * p[i]
# ---------------------------------------------------------------------------
        .macro  PXB p, r, bmem
        vbroadcastsd \bmem, %ymm3
        movq    -16(%rbp), %rdx
        xorq    %rax, %rax
0:
        movq    %rdx, %rcx
        subq    %rax, %rcx
        cmpq    $8, %rcx
        jb      1f
        vmovupd (\p,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd (\r,%rax,8), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (\p,%rax,8)
        vmovupd 32(\p,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(\r,%rax,8), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, 32(\p,%rax,8)
        addq    $8, %rax
        jmp     0b
1:
        cmpq    $4, %rcx
        jb      2f
        vmovupd (\p,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd (\r,%rax,8), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (\p,%rax,8)
        addq    $4, %rax
        jmp     0b
2:
        testq   %rcx, %rcx
        jz      3f
4:
        vmovsd  (\p,%rax,8), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (\r,%rax,8), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (\p,%rax,8)
        incq    %rax
        decq    %rcx
        jnz     4b
3:
        .endm

# ---------------------------------------------------------------------------
#  INITRES  :  r = b - ap ; p = r ; rr = r.r   (ap holds A*x)
# ---------------------------------------------------------------------------
        .macro  INITRES
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm10, %ymm10, %ymm10
        movq    -16(%rbp), %rdx
        xorq    %rax, %rax
0:
        movq    %rdx, %rcx
        subq    %rax, %rcx
        cmpq    $8, %rcx
        jb      1f
        vmovupd (%r12,%rax,8), %ymm2
        vmovupd (%r15,%rax,8), %ymm3
        vsubpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        vmovupd %ymm2, (%r14,%rax,8)
        vmulpd  %ymm2, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r12,%rax,8), %ymm2
        vmovupd 32(%r15,%rax,8), %ymm3
        vsubpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, 32(%r13,%rax,8)
        vmovupd %ymm2, 32(%r14,%rax,8)
        vmulpd  %ymm2, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        jmp     0b
1:
        cmpq    $4, %rcx
        jb      2f
        vmovupd (%r12,%rax,8), %ymm2
        vmovupd (%r15,%rax,8), %ymm3
        vsubpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        vmovupd %ymm2, (%r14,%rax,8)
        vmulpd  %ymm2, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $4, %rax
        jmp     0b
2:
        testq   %rcx, %rcx
        jz      3f
4:
        vmovsd  (%r12,%rax,8), %xmm2
        vsubsd  (%r15,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        vmovsd  %xmm2, (%r14,%rax,8)
        vmulsd  %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm10, %xmm10
        incq    %rax
        decq    %rcx
        jnz     4b
3:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm10, %xmm0, %xmm0
        vmovsd  %xmm0, -8(%rbp)
        .endm

# ---------------------------------------------------------------------------
#  SUBROW src :  out[off] -= src[off]  for off = 0..nz-1
#      uses \src (destroyed), rdx (dst copy), rcx (count)
# ---------------------------------------------------------------------------
        .macro  SUBROW src
        movq    %rsi, %rdx
        movq    -48(%rbp), %rcx
0:
        cmpq    $4, %rcx
        jb      1f
        vmovupd (\src), %ymm0
        vmovupd (%rdx), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, \src
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     0b
1:
        testq   %rcx, %rcx
        jz      2f
3:
        vmovsd  (\src), %xmm0
        vmovsd  (%rdx), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)
        addq    $8, \src
        addq    $8, %rdx
        decq    %rcx
        jnz     3b
2:
        .endm

# ===========================================================================
        .p2align 4
        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $112, %rsp

        # ---- constants -------------------------------------------------
        vbroadcastsd .LC6(%rip), %ymm6          # 6.0 as a vector constant
        vmovsd       .LC6(%rip), %xmm7          # 6.0 as a scalar constant

        # ---- arguments -------------------------------------------------
        # rdi=nx  rsi=ny  rdx=nz  rcx=iters  r8=b  r9=x  [rbp+16]=work
        movq    %rdi, -32(%rbp)                 # nx
        movq    %rsi, -40(%rbp)                 # ny
        movq    %rdx, -48(%rbp)                 # nz
        movq    %rcx, -56(%rbp)                 # iters
        movq    %r8, %r12                       # b
        movq    %r9, %rbx                       # x
        movq    16(%rbp), %r13                  # work (r)

        # ---- N and strides ---------------------------------------------
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax                      # N = nx*ny*nz
        movq    %rax, -16(%rbp)
        movq    %rsi, %rax
        imulq   %rdx, %rax                      # ny*nz
        leaq    (,%rax,8), %rax                 # x stride in bytes
        movq    %rax, -24(%rbp)

        # ---- work layout -----------------------------------------------
        movq    -16(%rbp), %rax
        leaq    (%r13,%rax,8), %r14             # p  = work + 8N
        leaq    (%r13,%rax,16), %r15            # ap = work + 16N

        # ---- r = b - A x , p = r , rr = r.r ----------------------------
        movq    %rbx, %rdi                      # u   = x
        movq    %r15, %rsi                      # out = ap (scratch)
        leaq    .Lret1(%rip), %r11
        movq    %r11, -104(%rbp)
        jmpq    .Llap
.Lret1:
        INITRES

        # ================= main CG loop ================================
.Liter:
        movq    -56(%rbp), %rax
        testq   %rax, %rax
        jz      .Ldone
        decq    %rax
        movq    %rax, -56(%rbp)

        # ap = A p
        movq    %r14, %rdi
        movq    %r15, %rsi
        leaq    .Lret2(%rip), %r11
        movq    %r11, -104(%rbp)
        jmpq    .Llap
.Lret2:
        # alpha = (r.r) / (p.A p)
        DOT     %r14, %r15, %xmm5                       # pa = p^T Ap
        vmovsd  -8(%rbp), %xmm4                         # rr
        vdivsd  %xmm5, %xmm4, %xmm4                     # alpha = rr / pap
        vmovsd  %xmm4, -64(%rbp)

        # x += alpha * p
        XAY     %rbx, %r14, -64(%rbp)

        # r -= alpha * Ap
        YSUB    %r13, %r15, -64(%rbp)

        # rr_new = r.r ; beta = rr_new / rr
        DOT     %r13, %r13, %xmm5                       # rr_new
        vmovsd  -8(%rbp), %xmm4                         # rr (old)
        vdivsd  %xmm4, %xmm5, %xmm4                     # beta = rr_new/rr
        vmovsd  %xmm4, -72(%rbp)
        vmovsd  %xmm5, -8(%rbp)                         # rr = rr_new

        # p = r + beta * p
        PXB     %r14, %r13, -72(%rbp)

        jmp     .Liter

.Ldone:
        vmovsd  -8(%rbp), %xmm0                         # return r.r
        addq    $112, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        retq

# ===========================================================================
#  .Llap :  rsi[ ] = A * rdi[ ]
#
#   A u (i,j,k) = 6 u(i,j,k) - u(i,j,k-1) - u(i,j,k+1)
#                            - u(i-1,j,k) - u(i+1,j,k)
#                            - u(i,j-1,k) - u(i,j+1,k)      (zero outside)
#
#   Entered with jmpq , return address in [rbp-104] , returned with jmpq.
#   Destroys : rdi, rsi, rax, rcx, rdx, r8, r9, r10, ymm/xmm
#   Preserves: rbx, rbp, r12, r13, r14, r15
# ===========================================================================
.Llap:
        xorq    %r8, %r8                                # i = 0
.Llap_i:
        xorq    %r9, %r9                                # j = 0
        movq    -48(%rbp), %rdx
        leaq    (,%rdx,8), %r10                         # z stride (bytes)

.Llap_j:
        # ---------- z-line : 6 u - u(k-1) - u(k+1) ----------------------
        movq    -48(%rbp), %rcx                         # rcx = nz
        cmpq    $1, %rcx
        je      .Lz_one

        # element k = 0 : no left neighbour
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vsubsd  8(%rdi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)

        # element k = nz-1 : no right neighbour
        leaq    -1(%rcx), %rax
        vmovsd  (%rdi,%rax,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vsubsd  -8(%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rax,8)

        # interior k = 1 .. nz-2
        subq    $2, %rcx
        jle     .Lz_done
        leaq    8(%rdi), %rdx
        leaq    8(%rsi), %rax
.Lz_vec:
        cmpq    $4, %rcx
        jb      .Lz_tail
        vmovupd (%rdx), %ymm0
        vmovupd -8(%rdx), %ymm1
        vmovupd 8(%rdx), %ymm2
        vmulpd  %ymm6, %ymm0, %ymm0                     # 6*u[k]
        vsubpd  %ymm1, %ymm0, %ymm0                     # - u[k-1]
        vsubpd  %ymm2, %ymm0, %ymm0                     # - u[k+1]
        vmovupd %ymm0, (%rax)
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %rcx
        jmp     .Lz_vec
.Lz_tail:
        testq   %rcx, %rcx
        jz      .Lz_done
.Lz_s:
        vmovsd  (%rdx), %xmm0
        vmovsd  -8(%rdx), %xmm1
        vmovsd  8(%rdx), %xmm2
        vmulsd  %xmm7, %xmm0, %xmm0
        vsubsd  %xmm1, %xmm0, %xmm0
        vsubsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rdx
        addq    $8, %rax
        decq    %rcx
        jnz     .Lz_s
        jmp     .Lz_done

.Lz_one:                                                # nz == 1
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
.Lz_done:

        # ---------- x-neighbour i-1 ------------------------------------
        testq   %r8, %r8
        jz      .Lno_xp
        movq    %rdi, %rax
        subq    -24(%rbp), %rax
        SUBROW  %rax
.Lno_xp:

        # ---------- x-neighbour i+1 ------------------------------------
        movq    %r8, %rdx
        incq    %rdx
        cmpq    -32(%rbp), %rdx
        jae     .Lno_xn
        movq    %rdi, %rax
        addq    -24(%rbp), %rax
        SUBROW  %rax
.Lno_xn:

        # ---------- y-neighbour j-1 ------------------------------------
        testq   %r9, %r9
        jz      .Lno_yp
        movq    %rdi, %rax
        subq    %r10, %rax
        SUBROW  %rax
.Lno_yp:

        # ---------- y-neighbour j+1 ------------------------------------
        movq    %r9, %rdx
        incq    %rdx
        cmpq    -40(%rbp), %rdx
        jae     .Lno_yn
        movq    %rdi, %rax
        addq    %r10, %rax
        SUBROW  %rax
.Lno_yn:

        # ---------- next j ---------------------------------------------
        incq    %r9
        addq    %r10, %rdi
        addq    %r10, %rsi
        cmpq    -40(%rbp), %r9
        jb      .Llap_j

        # ---------- next i ---------------------------------------------
        incq    %r8
        cmpq    -32(%rbp), %r8
        jb      .Llap_i

        jmpq    *-104(%rbp)

        .size   cg, .-cg

        .section .rodata
        .align  32
.LC6:
        .double 6.0
