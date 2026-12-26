# =============================================================================
#  double cg(long nx, long ny, long nz, long iters,
#            const double *b, double *x, double *work);
#
#  Grid index(i,j,k) = (i*ny + j)*nz + k
#
#  work layout:  [0 , N)   -> r
#                [N , 2N)  -> p
#                [2N, 3N)  -> A*v   (scratch: A*x at start, A*p each iteration)
#
#  GNU as, AT&T syntax, x86-64 System V ABI, SSE2/AVX/AVX2 only (no AVX-512),
#  no external calls.
# =============================================================================

        .file   "cg.s"
        .text

# ---------------------------------------------------------------------------
#  .Ldot :  %xmm0 = sum_i (%rdi)[i] * (%rsi)[i]     N = -80(%rbp)
#  clobbers rax, rcx, xmm0-4
# ---------------------------------------------------------------------------
        .p2align 4
.Ldot:
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        movq    -80(%rbp), %rcx
        xorq    %rax, %rax
.Ldot8:
        cmpq    $8, %rcx
        jb      .Ldot4
        vmovupd (%rdi,%rax,8), %ymm3
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rdi,%rax,8), %ymm3
        vmovupd 32(%rsi,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        subq    $8, %rcx
        jmp     .Ldot8
.Ldot4:
        cmpq    $4, %rcx
        jb      .Ldots
        vmovupd (%rdi,%rax,8), %ymm3
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $4, %rax
        subq    $4, %rcx
.Ldots:
        testq   %rcx, %rcx
        jz      .Ldotred
.Ldots1:
        vmovsd  (%rdi,%rax,8), %xmm3
        vmulsd  (%rsi,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %rax
        decq    %rcx
        jnz     .Ldots1
.Ldotred:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        ret

# ---------------------------------------------------------------------------
#  .Llcomb :  (%rdi)[i] += %xmm0[0] * (%rsi)[i]     N = -80(%rbp)
#  clobbers rax, rcx, xmm0-3
# ---------------------------------------------------------------------------
        .p2align 4
.Llcomb:
        vunpcklpd %xmm0, %xmm0, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3
        movq    -80(%rbp), %rcx
        xorq    %rax, %rax
.Llc8:
        cmpq    $8, %rcx
        jb      .Llc4
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%rdi,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdi,%rax,8)
        vmovupd 32(%rsi,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd 32(%rdi,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, 32(%rdi,%rax,8)
        addq    $8, %rax
        subq    $8, %rcx
        jmp     .Llc8
.Llc4:
        cmpq    $4, %rcx
        jb      .Llcs
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%rdi,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdi,%rax,8)
        addq    $4, %rax
        subq    $4, %rcx
.Llcs:
        testq   %rcx, %rcx
        jz      .Llcdone
.Llcs1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%rdi,%rax,8), %xmm1, %xmm2
        vmovsd  %xmm2, (%rdi,%rax,8)
        incq    %rax
        decq    %rcx
        jnz     .Llcs1
.Llcdone:
        ret

# ---------------------------------------------------------------------------
#  .Lpupd :  (%rdi)[i] = (%rsi)[i] + %xmm0[0] * (%rdi)[i]     N = -80(%rbp)
#            used for   p = r + beta * p
#  clobbers rax, rcx, xmm0-3
# ---------------------------------------------------------------------------
        .p2align 4
.Lpupd:
        vunpcklpd %xmm0, %xmm0, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3
        movq    -80(%rbp), %rcx
        xorq    %rax, %rax
.Lpu8:
        cmpq    $8, %rcx
        jb      .Lpu4
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%rsi,%rax,8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        vmovupd 32(%rdi,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd 32(%rsi,%rax,8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rdi,%rax,8)
        addq    $8, %rax
        subq    $8, %rcx
        jmp     .Lpu8
.Lpu4:
        cmpq    $4, %rcx
        jb      .Lpus
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%rsi,%rax,8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        addq    $4, %rax
        subq    $4, %rcx
.Lpus:
        testq   %rcx, %rcx
        jz      .Lpudone
.Lpus1:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%rsi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        incq    %rax
        decq    %rcx
        jnz     .Lpus1
.Lpudone:
        ret

# ---------------------------------------------------------------------------
#  .Linitres :  (%rdx)[i] = (%rdi)[i] - (%rsi)[i]
#               (%rcx)[i] = (%rdx)[i]
#               returns sum_i (%rdx)[i]^2 in %xmm0
#  clobbers rax, rcx, rdx, rdi, rsi, r8, xmm0-6
# ---------------------------------------------------------------------------
        .p2align 4
.Linitres:
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        movq    -80(%rbp), %r8
        xorq    %rax, %rax
.Lir8:
        cmpq    $8, %r8
        jb      .Lir4
        vmovupd (%rdi,%rax,8), %ymm3
        vmovupd (%rsi,%rax,8), %ymm5
        vsubpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx,%rax,8)
        vmovupd %ymm3, (%rcx,%rax,8)
        vmulpd  %ymm3, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rdi,%rax,8), %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm6
        vsubpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, 32(%rdx,%rax,8)
        vmovupd %ymm4, 32(%rcx,%rax,8)
        vmulpd  %ymm4, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        addq    $8, %rax
        subq    $8, %r8
        jmp     .Lir8
.Lir4:
        cmpq    $4, %r8
        jb      .Lirs
        vmovupd (%rdi,%rax,8), %ymm3
        vmovupd (%rsi,%rax,8), %ymm5
        vsubpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx,%rax,8)
        vmovupd %ymm3, (%rcx,%rax,8)
        vmulpd  %ymm3, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $4, %rax
        subq    $4, %r8
.Lirs:
        testq   %r8, %r8
        jz      .Lirred
.Lirs1:
        vmovsd  (%rdi,%rax,8), %xmm3
        vsubsd  (%rsi,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx,%rax,8)
        vmovsd  %xmm3, (%rcx,%rax,8)
        vmulsd  %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        incq    %rax
        decq    %r8
        jnz     .Lirs1
.Lirred:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        ret

# ---------------------------------------------------------------------------
#  .Lzpass :  (%rsi)[k] = 6*(%rdi)[k] - (%rdi)[k-1] - (%rdi)[k+1]
#             z-neighbours outside the row are zero
#  clobbers rax, rcx, rdx, rdi, rsi, xmm/ymm 0-5
# ---------------------------------------------------------------------------
        .p2align 4
.Lzpass:
        vmovupd .LC6(%rip), %ymm5
        vmovsd  .LC6(%rip), %xmm4
        movq    -64(%rbp), %rcx               # nz
        cmpq    $1, %rcx
        je      .Lzp_one
        # k = 0
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vsubsd  8(%rdi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        # k = nz-1
        leaq    -1(%rcx), %rax
        vmovsd  (%rdi,%rax,8), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vsubsd  -8(%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rax,8)
        # interior k = 1 .. nz-2
        subq    $2, %rcx
        jle     .Lzp_done
        leaq    8(%rdi), %rdx
        leaq    8(%rsi), %rax
.Lzp_vec:
        cmpq    $4, %rcx
        jb      .Lzp_tail
        vmovupd (%rdx), %ymm0
        vmovupd -8(%rdx), %ymm1
        vmovupd 8(%rdx), %ymm2
        vmulpd  %ymm5, %ymm0, %ymm0
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %rcx
        jmp     .Lzp_vec
.Lzp_tail:
        testq   %rcx, %rcx
        jz      .Lzp_done
.Lzp_s:
        vmovsd  (%rdx), %xmm0
        vmovsd  -8(%rdx), %xmm1
        vmovsd  8(%rdx), %xmm2
        vmulsd  %xmm4, %xmm0, %xmm0
        vsubsd  %xmm1, %xmm0, %xmm0
        vsubsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rdx
        addq    $8, %rax
        decq    %rcx
        jnz     .Lzp_s
.Lzp_done:
        ret
.Lzp_one:
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        ret

# ---------------------------------------------------------------------------
#  .Lsubrow :  (%rsi)[i] -= (%rdi)[i]        row length nz = -64(%rbp)
#  clobbers rax, rcx, rdi, rsi, xmm0-1 / ymm0-1
# ---------------------------------------------------------------------------
        .p2align 4
.Lsubrow:
        movq    -64(%rbp), %rcx
        xorq    %rax, %rax
.Lsr_4:
        cmpq    $4, %rcx
        jb      .Lsr_1
        vmovupd (%rdi,%rax,8), %ymm0
        vmovupd (%rsi,%rax,8), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%rax,8)
        addq    $4, %rax
        subq    $4, %rcx
        jmp     .Lsr_4
.Lsr_1:
        testq   %rcx, %rcx
        jz      .Lsr_done
.Lsr_s:
        vmovsd  (%rdi,%rax,8), %xmm0
        vmovsd  (%rsi,%rax,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rax,8)
        incq    %rax
        decq    %rcx
        jnz     .Lsr_s
.Lsr_done:
        ret

# ---------------------------------------------------------------------------
#  .Lsub4 :  dst[rdi][i] = dst[rdi][i]
#                      - n1[rsi][i] - n2[rdx][i] - n3[rcx][i] - n4[r8][i]
#  clobbers rax, r9, xmm0-4 / ymm0-4
# ---------------------------------------------------------------------------
        .p2align 4
.Lsub4:
        movq    -64(%rbp), %r9
        xorq    %rax, %rax
.Ls4_8:
        cmpq    $8, %r9
        jb      .Ls4_4
        vmovupd (%rdi,%rax,8), %ymm0
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmovupd (%rcx,%rax,8), %ymm3
        vmovupd (%r8,%rax,8), %ymm4
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  %ymm2, %ymm0, %ymm0
        vsubpd  %ymm3, %ymm0, %ymm0
        vsubpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        vmovupd 32(%rdi,%rax,8), %ymm0
        vmovupd 32(%rsi,%rax,8), %ymm1
        vmovupd 32(%rdx,%rax,8), %ymm2
        vmovupd 32(%rcx,%rax,8), %ymm3
        vmovupd 32(%r8,%rax,8), %ymm4
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  %ymm2, %ymm0, %ymm0
        vsubpd  %ymm3, %ymm0, %ymm0
        vsubpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, 32(%rdi,%rax,8)
        addq    $8, %rax
        subq    $8, %r9
        jmp     .Ls4_8
.Ls4_4:
        cmpq    $4, %r9
        jb      .Ls4_1
        vmovupd (%rdi,%rax,8), %ymm0
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmovupd (%rcx,%rax,8), %ymm3
        vmovupd (%r8,%rax,8), %ymm4
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  %ymm2, %ymm0, %ymm0
        vsubpd  %ymm3, %ymm0, %ymm0
        vsubpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        subq    $4, %r9
.Ls4_1:
        testq   %r9, %r9
        jz      .Ls4_done
.Ls4_s:
        vmovsd  (%rdi,%rax,8), %xmm0
        vmovsd  (%rsi,%rax,8), %xmm1
        vmovsd  (%rdx,%rax,8), %xmm2
        vmovsd  (%rcx,%rax,8), %xmm3
        vmovsd  (%r8,%rax,8), %xmm4
        vsubsd  %xmm1, %xmm0, %xmm0
        vsubsd  %xmm2, %xmm0, %xmm0
        vsubsd  %xmm3, %xmm0, %xmm0
        vsubsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        decq    %r9
        jnz     .Ls4_s
.Ls4_done:
        ret

# ---------------------------------------------------------------------------
#  .Llap :  (%rsi) = A * (%rdi)    7-point Dirichlet Laplacian
#
#   r12 = current u row, r13 = current out row, r14 = i, r15 = j.
#  Clobbers caller-saved regs only (r12-r15 saved/restored).
# ---------------------------------------------------------------------------
        .p2align 4
.Llap:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                      # keep 16-byte stack alignment

        movq    %rdi, %r12
        movq    %rsi, %r13
        xorq    %r14, %r14                    # i = 0
.Llap_i:
        xorq    %r15, %r15                    # j = 0
.Llap_j:
        # ---- interior test: 0 < i < nx-1 and 0 < j < ny-1 ? ------------
        movq    %r14, %rax
        testq   %rax, %rax
        jz      .Lrow_gen
        incq    %rax
        cmpq    -48(%rbp), %rax               # nx
        jae     .Lrow_gen
        movq    %r15, %rax
        testq   %rax, %rax
        jz      .Lrow_gen
        incq    %rax
        cmpq    -56(%rbp), %rax               # ny
        jae     .Lrow_gen

        # ---- interior row : z-part + the four x/y neighbours ------------
        movq    %r12, %rdi
        movq    %r13, %rsi
        call    .Lzpass
        movq    %r13, %rdi
        movq    %r12, %rsi
        subq    -96(%rbp), %rsi
        movq    %r12, %rdx
        addq    -96(%rbp), %rdx
        movq    %r12, %rcx
        subq    -88(%rbp), %rcx
        movq    %r12, %r8
        addq    -88(%rbp), %r8
        call    .Lsub4
        jmp     .Lj_next

        # ---- boundary row : z-part + individual neighbours --------------
.Lrow_gen:
        movq    %r12, %rdi
        movq    %r13, %rsi
        call    .Lzpass
        testq   %r14, %r14
        jz      .Lg_xp
        movq    %r13, %rsi
        movq    %r12, %rdi
        subq    -96(%rbp), %rdi
        call    .Lsubrow
.Lg_xp:
        movq    %r14, %rax
        incq    %rax
        cmpq    -48(%rbp), %rax
        jae     .Lg_ym
        movq    %r13, %rsi
        movq    %r12, %rdi
        addq    -96(%rbp), %rdi
        call    .Lsubrow
.Lg_ym:
        testq   %r15, %r15
        jz      .Lg_yp
        movq    %r13, %rsi
        movq    %r12, %rdi
        subq    -88(%rbp), %rdi
        call    .Lsubrow
.Lg_yp:
        movq    %r15, %rax
        incq    %rax
        cmpq    -56(%rbp), %rax
        jae     .Lj_next
        movq    %r13, %rsi
        movq    %r12, %rdi
        addq    -88(%rbp), %rdi
        call    .Lsubrow

        # ---- next row ---------------------------------------------------
.Lj_next:
        incq    %r15
        addq    -88(%rbp), %r12
        addq    -88(%rbp), %r13
        cmpq    -56(%rbp), %r15
        jb      .Llap_j
        incq    %r14
        cmpq    -48(%rbp), %r14
        jb      .Llap_i

        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

# ===========================================================================
#                              cg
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
        subq    $136, %rsp                    # 16-byte aligned for calls

        # ---- save arguments -------------------------------------------
        movq    %rdi, -48(%rbp)               # nx
        movq    %rsi, -56(%rbp)               # ny
        movq    %rdx, -64(%rbp)               # nz
        movq    %rcx, -72(%rbp)               # iters
        movq    %r8, %r12                     # b
        movq    %r9, %rbx                     # x
        movq    16(%rbp), %r13                # work

        # ---- sizes ----------------------------------------------------
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax                    # N = nx*ny*nz
        movq    %rax, -80(%rbp)

        leaq    (,%rdx,8), %rax               # rowbytes = nz*8
        movq    %rax, -88(%rbp)
        imulq   %rsi, %rax                    # planebytes = ny*nz*8
        movq    %rax, -96(%rbp)

        # ---- work layout ---------------------------------------------
        movq    -80(%rbp), %rax
        leaq    (%r13,%rax,8), %r14           # p  = work + 8N
        leaq    (%r14,%rax,8), %r15           # ap = work + 16N

        # ---- ap = A x -------------------------------------------------
        movq    %rbx, %rdi
        movq    %r15, %rsi
        call    .Llap

        # ---- r = b - A x ; p = r ; rr = r.r ---------------------------
        movq    %r12, %rdi
        movq    %r15, %rsi
        movq    %r13, %rdx
        movq    %r14, %rcx
        call    .Linitres
        vmovsd  %xmm0, -104(%rbp)             # rr

        # =================== CG iterations ================================
.Liter:
        movq    -72(%rbp), %rax
        testq   %rax, %rax
        jz      .Ldone
        decq    %rax
        movq    %rax, -72(%rbp)

        # ap = A p
        movq    %r14, %rdi
        movq    %r15, %rsi
        call    .Llap

        # pap = p . ap
        movq    %r14, %rdi
        movq    %r15, %rsi
        call    .Ldot

        # alpha = rr / pap
        vmovsd  -104(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, -112(%rbp)

        # x = x + alpha * p
        movq    %rbx, %rdi
        movq    %r14, %rsi
        vmovsd  -112(%rbp), %xmm0
        call    .Llcomb

        # r = r - alpha * ap  ==  r + (-alpha) * ap
        movq    %r13, %rdi
        movq    %r15, %rsi
        vmovsd  -112(%rbp), %xmm0
        vxorpd  .LCsign(%rip), %xmm0, %xmm0
        call    .Llcomb

        # rr_new = r . r
        movq    %r13, %rdi
        movq    %r13, %rsi
        call    .Ldot

        # beta = rr_new / rr
        vdivsd  -104(%rbp), %xmm0, %xmm1
        vmovsd  %xmm1, -120(%rbp)
        vmovsd  %xmm0, -104(%rbp)             # rr = rr_new

        # p = r + beta * p
        movq    %r14, %rdi                    # p  (dst)
        movq    %r13, %rsi                    # r  (src)
        vmovsd  -120(%rbp), %xmm0             # beta
        call    .Lpupd

        jmp     .Liter

.Ldone:
        vmovsd  -104(%rbp), %xmm0             # return r.r
        addq    $136, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg

        .section .rodata
        .align  16
.LCsign:
        .quad   0x8000000000000000
        .quad   0x8000000000000000
        .align  32
.LC6:
        .double 6.0, 6.0, 6.0, 6.0

        .section .note.GNU-stack,"",@progbits
