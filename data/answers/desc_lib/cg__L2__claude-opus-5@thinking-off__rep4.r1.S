/* call-id: 561897 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)

   iters steps of conjugate gradient for A x = b, A = 7-point Laplacian
   on an nx*ny*nz grid with zero Dirichlet boundary conditions.
   Index of point (i,j,k) is (i*ny + j)*nz + k.

   work (3n doubles) is used as   r = work, p = work+n, Ap = work+2n.
   Returns r_iters^T r_iters.

   Only SSE2/AVX/AVX2 are used.  No external calls; the two internal
   helpers are reached with call/ret to local labels.
*/

        .text
        .globl  cg
        .type   cg, @function

/* ------------------------- stack frame map ---------------------------
   Callee-saved registers are pushed *before* %rbp is used as the frame
   pointer, so the spill slots below can never collide with them.

   all offsets relative to %rbp (frame is 320 bytes)

     -8    nx
    -16    ny
    -24    nz
    -32    iters
    -40    b
    -48    x
    -56    r      (= work)
    -64    p      (= work + n)
    -72    Ap     (= work + 2n)
    -80    n      (= nx*ny*nz)
    -88    nyz    (= ny*nz)
    -96    rr
   -104    alpha
   -112    beta
   -120    spmv: src
   -128    spmv: dst
   -136    spmv: i
   -144    spmv: j
   -152    spmv: line ptr  i-1 (0 = none)
   -160    spmv: line ptr  i+1 (0 = none)
   -168    spmv: line ptr  j-1 (0 = none)
   -176    spmv: line ptr  j+1 (0 = none)
   -184    spmv: center line ptr (src + base)
   -192    spmv: dst line ptr    (dst + base)
   -200    m   (CG iteration counter)
   -------------------------------------------------------------------- */

cg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $320, %rsp
        andq    $-32, %rsp              /* keep plenty of room below rbp */

        movq    %rdi, -8(%rbp)          /* nx    */
        movq    %rsi, -16(%rbp)         /* ny    */
        movq    %rdx, -24(%rbp)         /* nz    */
        movq    %rcx, -32(%rbp)         /* iters */
        movq    %r8,  -40(%rbp)         /* b     */
        movq    %r9,  -48(%rbp)         /* x     */

        movq    %rsi, %rax
        imulq   %rdx, %rax              /* nyz = ny*nz */
        movq    %rax, -88(%rbp)
        imulq   %rdi, %rax              /* n = nx*ny*nz */
        movq    %rax, -80(%rbp)

        /* 7th argument (work): return address of cg is at 8(%rbp) only if
           nothing else were pushed.  We pushed 5 regs then rbp, so the
           original rsp at entry = rbp + 8 (rbp) + 40 (5 regs) = rbp+48;
           return address at rbp+48, first stack arg at rbp+56. */
        movq    56(%rbp), %r10          /* work */
        movq    %r10, -56(%rbp)                 /* r  */
        leaq    (%r10,%rax,8), %r11
        movq    %r11, -64(%rbp)                 /* p  */
        leaq    (%r11,%rax,8), %r11
        movq    %r11, -72(%rbp)                 /* Ap */

/* ---------------- r = A*x,  then r = b - r,  p = r,  rr = r.r ------- */
        movq    -48(%rbp), %rsi         /* src = x */
        movq    -56(%rbp), %rdi         /* dst = r */
        call    .Lspmv

        movq    -80(%rbp), %rcx         /* n */
        movq    -40(%rbp), %rsi         /* b */
        movq    -56(%rbp), %rdi         /* r */
        movq    -64(%rbp), %rdx         /* p */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rax, %rax
        movq    %rcx, %r11
        andq    $-4, %r11
        testq   %r11, %r11
        je      .Linit_tail
.Linit_loop4:
        vmovupd (%rsi,%rax,8), %ymm1            /* b */
        vsubpd  (%rdi,%rax,8), %ymm1, %ymm1     /* b - Ax */
        vmovupd %ymm1, (%rdi,%rax,8)            /* r */
        vmovupd %ymm1, (%rdx,%rax,8)            /* p */
        vmulpd  %ymm1, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Linit_loop4
.Linit_tail:
        cmpq    %rcx, %rax
        jae     .Linit_red
.Linit_loop1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vsubsd  (%rdi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        vmovsd  %xmm1, (%rdx,%rax,8)
        vmulsd  %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Linit_loop1
.Linit_red:
        vextractf128 $1, %ymm3, %xmm1
        vaddpd  %xmm3, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -96(%rbp)        /* rr = r0.r0 */

/* --------------------------- main CG loop --------------------------- */
        movq    $0, -200(%rbp)          /* m = 0 */
.Lmain:
        movq    -200(%rbp), %rax
        cmpq    -32(%rbp), %rax
        jge     .Ldone

        /* Ap = A*p */
        movq    -64(%rbp), %rsi
        movq    -72(%rbp), %rdi
        call    .Lspmv

        /* pAp = p . Ap */
        movq    -64(%rbp), %rsi
        movq    -72(%rbp), %rdi
        movq    -80(%rbp), %rcx
        call    .Ldot

        /* guard against a zero denominator (r == 0 exactly) */
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        jp      .Lalpha_ok
        je      .Ldone
.Lalpha_ok:
        vmovsd  -96(%rbp), %xmm2        /* rr */
        vdivsd  %xmm0, %xmm2, %xmm2     /* alpha = rr / pAp */
        vmovsd  %xmm2, -104(%rbp)

        /* x += alpha*p ; r -= alpha*Ap ; nrr = r.r */
        movq    -48(%rbp), %rsi         /* x  */
        movq    -64(%rbp), %rdi         /* p  */
        movq    -56(%rbp), %r8          /* r  */
        movq    -72(%rbp), %r9          /* Ap */
        movq    -80(%rbp), %rcx         /* n  */
        vbroadcastsd -104(%rbp), %ymm7
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
        movq    %rcx, %r11
        andq    $-4, %r11
        testq   %r11, %r11
        je      .Lupd_tail
.Lupd_loop4:
        vmovupd (%rdi,%rax,8), %ymm1    /* p  */
        vmovupd (%rsi,%rax,8), %ymm2    /* x  */
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi,%rax,8)
        vmovupd (%r9,%rax,8), %ymm4     /* Ap */
        vmovupd (%r8,%rax,8), %ymm5     /* r  */
        vmulpd  %ymm7, %ymm4, %ymm4
        vsubpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r8,%rax,8)
        vmulpd  %ymm5, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lupd_loop4
.Lupd_tail:
        cmpq    %rcx, %rax
        jae     .Lupd_red
.Lupd_loop1:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmovsd  (%rsi,%rax,8), %xmm2
        vmulsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi,%rax,8)
        vmovsd  (%r9,%rax,8), %xmm4
        vmovsd  (%r8,%rax,8), %xmm5
        vmulsd  %xmm7, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8,%rax,8)
        vmulsd  %xmm5, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Lupd_loop1
.Lupd_red:
        vextractf128 $1, %ymm3, %xmm1
        vaddpd  %xmm3, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* new rr */

        vmovsd  -96(%rbp), %xmm2        /* old rr */
        vmovsd  %xmm0, -96(%rbp)
        vdivsd  %xmm2, %xmm0, %xmm1     /* beta = new/old */
        vmovsd  %xmm1, -112(%rbp)

        /* skip the p update after the final iteration */
        movq    -200(%rbp), %rax
        addq    $1, %rax
        cmpq    -32(%rbp), %rax
        jge     .Lnext

        /* p = r + beta*p */
        movq    -56(%rbp), %rsi         /* r */
        movq    -64(%rbp), %rdi         /* p */
        movq    -80(%rbp), %rcx
        vbroadcastsd -112(%rbp), %ymm7
        xorq    %rax, %rax
        movq    %rcx, %r11
        andq    $-4, %r11
        testq   %r11, %r11
        je      .Lp_tail
.Lp_loop4:
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  (%rsi,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lp_loop4
.Lp_tail:
        cmpq    %rcx, %rax
        jae     .Lnext
.Lp_loop1:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vaddsd  (%rsi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Lp_loop1
.Lnext:
        movq    -200(%rbp), %rax
        addq    $1, %rax
        movq    %rax, -200(%rbp)
        jmp     .Lmain

.Ldone:
        vmovsd  -96(%rbp), %xmm0
        vzeroupper
        movq    %rbp, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

/* =====================================================================
   .Ldot   xmm0 = sum_{t<rcx} rsi[t] * rdi[t]
   clobbers: rax, r11, xmm/ymm 0-3.
   ===================================================================== */
.Ldot:
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
        movq    %rcx, %r11
        andq    $-4, %r11
        testq   %r11, %r11
        je      .Ldot_tail
.Ldot_loop4:
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  (%rdi,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Ldot_loop4
.Ldot_tail:
        cmpq    %rcx, %rax
        jae     .Ldot_red
.Ldot_loop1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdi,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Ldot_loop1
.Ldot_red:
        vextractf128 $1, %ymm3, %xmm1
        vaddpd  %xmm3, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        ret

/* =====================================================================
   .Lspmv   dst(%rdi) = A * src(%rsi)

   Processed line by line: for fixed (i,j) the nz contiguous entries
   k = 0..nz-1 form one line.  Pass 1 computes
        dst[k] = 6*src[k] - src[i-1 line][k] - src[i+1 line][k]
                          - src[j-1 line][k] - src[j+1 line][k]
   with AVX over the whole line (absent neighbours simply skipped),
   and pass 2 subtracts the in-line k-1 / k+1 couplings using
   unaligned shifted loads, with the two line ends done scalar.

   Loop state (i, j, src, dst and the four neighbour line pointers)
   lives in the frame so the inner vector loops may use every
   caller-saved GPR freely.  No callee-saved register is touched.
   ===================================================================== */
.Lspmv:
        movq    %rsi, -120(%rbp)        /* src */
        movq    %rdi, -128(%rbp)        /* dst */
        vbroadcastsd .Lsix(%rip), %ymm15

        movq    $0, -136(%rbp)          /* i = 0 */
.Lsp_i:
        movq    -136(%rbp), %r10
        cmpq    -8(%rbp), %r10
        jge     .Lsp_iend

        movq    $0, -144(%rbp)          /* j = 0 */
.Lsp_j:
        movq    -144(%rbp), %r11
        cmpq    -16(%rbp), %r11
        jge     .Lsp_jend

        /* base = (i*ny + j)*nz  (in elements) */
        movq    -136(%rbp), %rax        /* i */
        imulq   -16(%rbp), %rax         /* i*ny */
        addq    -144(%rbp), %rax        /* + j */
        imulq   -24(%rbp), %rax         /* * nz */

        movq    -120(%rbp), %rsi
        leaq    (%rsi,%rax,8), %rsi     /* center line in src */
        movq    %rsi, -184(%rbp)
        movq    -128(%rbp), %rdi
        leaq    (%rdi,%rax,8), %rdi     /* line in dst */
        movq    %rdi, -192(%rbp)

        movq    -88(%rbp), %r8          /* nyz */
        shlq    $3, %r8                 /* nyz*8 bytes */
        movq    -24(%rbp), %r9          /* nz */
        shlq    $3, %r9                 /* nz*8 bytes */

        /* i-1 neighbour line */
        xorq    %rcx, %rcx
        cmpq    $0, -136(%rbp)
        jle     .Lsp_noim
        movq    %rsi, %rcx
        subq    %r8, %rcx
.Lsp_noim:
        movq    %rcx, -152(%rbp)

        /* i+1 neighbour line */
        xorq    %rcx, %rcx
        movq    -136(%rbp), %rax
        addq    $1, %rax
        cmpq    -8(%rbp), %rax
        jge     .Lsp_noip
        movq    %rsi, %rcx
        addq    %r8, %rcx
.Lsp_noip:
        movq    %rcx, -160(%rbp)

        /* j-1 neighbour line */
        xorq    %rcx, %rcx
        cmpq    $0, -144(%rbp)
        jle     .Lsp_nojm
        movq    %rsi, %rcx
        subq    %r9, %rcx
.Lsp_nojm:
        movq    %rcx, -168(%rbp)

        /* j+1 neighbour line */
        xorq    %rcx, %rcx
        movq    -144(%rbp), %rax
        addq    $1, %rax
        cmpq    -16(%rbp), %rax
        jge     .Lsp_nojp
        movq    %rsi, %rcx
        addq    %r9, %rcx
.Lsp_nojp:
        movq    %rcx, -176(%rbp)

/* ---- pass 1 : dst = 6*c - (available i/j neighbours) ---- */
        movq    -184(%rbp), %rsi        /* center  */
        movq    -192(%rbp), %rdi        /* out     */
        movq    -152(%rbp), %r8         /* im or 0 */
        movq    -160(%rbp), %r9         /* ip or 0 */
        movq    -168(%rbp), %r10        /* jm or 0 */
        movq    -176(%rbp), %r11        /* jp or 0 */
        movq    -24(%rbp), %rcx         /* nz      */

        xorq    %rax, %rax              /* k */
        movq    %rcx, %rdx
        andq    $-4, %rdx               /* nz & ~3 */
        testq   %rdx, %rdx
        je      .Lp1_tail
.Lp1_loop4:
        vmovupd (%rsi,%rax,8), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        testq   %r8, %r8
        je      1f
        vsubpd  (%r8,%rax,8), %ymm0, %ymm0
1:      testq   %r9, %r9
        je      2f
        vsubpd  (%r9,%rax,8), %ymm0, %ymm0
2:      testq   %r10, %r10
        je      3f
        vsubpd  (%r10,%rax,8), %ymm0, %ymm0
3:      testq   %r11, %r11
        je      4f
        vsubpd  (%r11,%rax,8), %ymm0, %ymm0
4:      vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Lp1_loop4
.Lp1_tail:
        cmpq    %rcx, %rax
        jae     .Lp1_end
.Lp1_loop1:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        testq   %r8, %r8
        je      5f
        vsubsd  (%r8,%rax,8), %xmm0, %xmm0
5:      testq   %r9, %r9
        je      6f
        vsubsd  (%r9,%rax,8), %xmm0, %xmm0
6:      testq   %r10, %r10
        je      7f
        vsubsd  (%r10,%rax,8), %xmm0, %xmm0
7:      testq   %r11, %r11
        je      8f
        vsubsd  (%r11,%rax,8), %xmm0, %xmm0
8:      vmovsd  %xmm0, (%rdi,%rax,8)
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Lp1_loop1
.Lp1_end:

/* ---- pass 2 : subtract the k-1 and k+1 couplings ---- */
        cmpq    $1, %rcx
        jle     .Lp2_end                /* nz == 1: no k neighbours */

        /* k = 0:  dst[0] -= src[1] */
        vmovsd  (%rdi), %xmm0
        vsubsd  8(%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        /* k = nz-1:  dst[nz-1] -= src[nz-2] */
        leaq    -1(%rcx), %rax
        vmovsd  (%rdi,%rax,8), %xmm0
        vsubsd  -8(%rsi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)

        cmpq    $2, %rcx
        jle     .Lp2_end

        /* interior k = 1 .. nz-2 */
        leaq    -1(%rcx), %rdx          /* exclusive end */
        movq    $1, %rax                /* k = 1 */
        movq    %rdx, %r8
        subq    %rax, %r8               /* count = nz-2 */
        andq    $-4, %r8
        addq    %rax, %r8               /* vector limit */
        cmpq    %r8, %rax
        jae     .Lp2_tail
.Lp2_loop4:
        vmovupd -8(%rsi,%rax,8), %ymm1  /* src[k-1 ...] */
        vmovupd 8(%rsi,%rax,8), %ymm2   /* src[k+1 ...] */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd (%rdi,%rax,8), %ymm0
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lp2_loop4
.Lp2_tail:
        cmpq    %rdx, %rax
        jae     .Lp2_end
.Lp2_loop1:
        vmovsd  -8(%rsi,%rax,8), %xmm1
        vaddsd  8(%rsi,%rax,8), %xmm1, %xmm1
        vmovsd  (%rdi,%rax,8), %xmm0
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        addq    $1, %rax
        cmpq    %rdx, %rax
        jb      .Lp2_loop1
.Lp2_end:

        movq    -144(%rbp), %rax        /* ++j */
        addq    $1, %rax
        movq    %rax, -144(%rbp)
        jmp     .Lsp_j
.Lsp_jend:
        movq    -136(%rbp), %rax        /* ++i */
        addq    $1, %rax
        movq    %rax, -136(%rbp)
        jmp     .Lsp_i
.Lsp_iend:
        ret

        .size   cg, .-cg

        .section .rodata
        .align  8
.Lsix:  .double 6.0
