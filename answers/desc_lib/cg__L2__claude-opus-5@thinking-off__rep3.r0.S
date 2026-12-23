/* call-id: 844706 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)

   Conjugate gradient for the 7-point Laplacian on an nx x ny x nz grid
   with zero Dirichlet boundary conditions.

   Register/stack layout:
     work        -> r   (n doubles)
     work + n    -> p   (n doubles)
     work + 2n   -> Ap  (n doubles)
*/

        .text
        .globl  cg
        .type   cg, @function

/* ---------------------------------------------------------------- */
/* Stack frame (relative to %rbp)                                   */
/*   -8   nx                                                        */
/*  -16   ny                                                        */
/*  -24   nz                                                        */
/*  -32   iters                                                     */
/*  -40   b                                                         */
/*  -48   x                                                         */
/*  -56   r                                                         */
/*  -64   p                                                         */
/*  -72   Ap                                                        */
/*  -80   n       = nx*ny*nz                                        */
/*  -88   nyz     = ny*nz                                           */
/*  -96   rr      (double) r^T r                                    */
/* -104   alpha / scratch (double)                                  */
/* -112   pAp     (double)                                          */
/* ---------------------------------------------------------------- */

cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $160, %rsp

        movq    %rdi, -8(%rbp)          /* nx */
        movq    %rsi, -16(%rbp)         /* ny */
        movq    %rdx, -24(%rbp)         /* nz */
        movq    %rcx, -32(%rbp)         /* iters */
        movq    %r8,  -40(%rbp)         /* b */
        movq    %r9,  -48(%rbp)         /* x */

        movq    16(%rbp), %r10          /* work */

        /* nyz = ny*nz ; n = nx*nyz */
        movq    %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, -88(%rbp)         /* nyz */
        imulq   %rdi, %rax
        movq    %rax, -80(%rbp)         /* n */

        /* r  = work, p = work + n, Ap = work + 2n */
        movq    %r10, -56(%rbp)
        leaq    (%r10,%rax,8), %r11
        movq    %r11, -64(%rbp)
        leaq    (%r11,%rax,8), %r11
        movq    %r11, -72(%rbp)

/* ---------------- r = A x  (into Ap buffer first, then r=b-Ax) --- */
        movq    -48(%rbp), %rsi         /* in  = x  */
        movq    -56(%rbp), %rdi         /* out = r  */
        call_stencil_1:
        /* inlined: apply stencil  r <- A*x */
        movq    %rsi, %r8
        movq    %rdi, %r9
        call    stencil_apply

        /* r = b - r ;  p = r ;  rr = r.r */
        movq    -40(%rbp), %rsi         /* b */
        movq    -56(%rbp), %rdi         /* r */
        movq    -64(%rbp), %rdx         /* p */
        movq    -80(%rbp), %rcx         /* n */
        vxorpd  %ymm4, %ymm4, %ymm4     /* accumulator */
        xorq    %rax, %rax
        movq    %rcx, %r8
        andq    $-4, %r8
        je      .Linit_tail
.Linit_loop:
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd (%rdi,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0     /* b - Ax */
        vmovupd %ymm0, (%rdi,%rax,8)
        vmovupd %ymm0, (%rdx,%rax,8)
        vfmadd231pd_emul_init:
        vmulpd  %ymm0, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Linit_loop
.Linit_tail:
        /* horizontal sum of ymm4 */
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4      /* xmm4 = partial rr */
        cmpq    %rcx, %rax
        jae     .Linit_done
.Linit_tloop:
        vmovsd  (%rsi,%rax,8), %xmm0
        vsubsd  (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        vmovsd  %xmm0, (%rdx,%rax,8)
        vmulsd  %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Linit_tloop
.Linit_done:
        vmovsd  %xmm4, -96(%rbp)        /* rr */

/* ---------------------- main iteration loop --------------------- */
        movq    -32(%rbp), %r15         /* remaining iterations */
        testq   %r15, %r15
        jle     .Lfinish

.Literate:
        /* Ap = A p */
        movq    -64(%rbp), %r8          /* in  = p  */
        movq    -72(%rbp), %r9          /* out = Ap */
        call    stencil_apply

        /* pAp = p . Ap */
        movq    -64(%rbp), %rsi
        movq    -72(%rbp), %rdi
        movq    -80(%rbp), %rcx
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rax, %rax
        movq    %rcx, %r8
        andq    $-4, %r8
        je      .Ldot_tail
.Ldot_loop:
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Ldot_loop
.Ldot_tail:
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        cmpq    %rcx, %rax
        jae     .Ldot_done
.Ldot_tloop:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  (%rdi,%rax,8), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot_tloop
.Ldot_done:
        vmovsd  %xmm4, -112(%rbp)       /* pAp */

        /* alpha = rr / pAp */
        vmovsd  -96(%rbp), %xmm0
        vdivsd  -112(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, -104(%rbp)       /* alpha */
        vbroadcastsd -104(%rbp), %ymm5  /* alpha broadcast */

        /* x += alpha*p ; r -= alpha*Ap ; new_rr = r.r */
        movq    -48(%rbp), %rbx         /* x  */
        movq    -64(%rbp), %rsi         /* p  */
        movq    -56(%rbp), %rdi         /* r  */
        movq    -72(%rbp), %r11         /* Ap */
        movq    -80(%rbp), %rcx
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rax, %rax
        movq    %rcx, %r8
        andq    $-4, %r8
        je      .Lupd_tail
.Lupd_loop:
        vmovupd (%rsi,%rax,8), %ymm0    /* p */
        vmovupd (%rbx,%rax,8), %ymm1    /* x */
        vmulpd  %ymm5, %ymm0, %ymm2     /* alpha*p */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rbx,%rax,8)

        vmovupd (%r11,%rax,8), %ymm0    /* Ap */
        vmovupd (%rdi,%rax,8), %ymm1    /* r */
        vmulpd  %ymm5, %ymm0, %ymm2     /* alpha*Ap */
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)

        vmulpd  %ymm1, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4

        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lupd_loop
.Lupd_tail:
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        cmpq    %rcx, %rax
        jae     .Lupd_done
        vmovsd  -104(%rbp), %xmm5
.Lupd_tloop:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  (%rbx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%rax,8)

        vmovsd  (%r11,%rax,8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  (%rdi,%rax,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)

        vmulsd  %xmm1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lupd_tloop
.Lupd_done:
        /* xmm4 = new rr */
        vmovsd  %xmm4, -120(%rbp)       /* new_rr */

        /* last iteration?  then skip the p update */
        decq    %r15
        jz      .Lstore_rr

        /* beta = new_rr / rr */
        vmovsd  -120(%rbp), %xmm0
        vdivsd  -96(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, -128(%rbp)
        vbroadcastsd -128(%rbp), %ymm5

        /* p = r + beta*p */
        movq    -56(%rbp), %rdi         /* r */
        movq    -64(%rbp), %rsi         /* p */
        movq    -80(%rbp), %rcx
        xorq    %rax, %rax
        movq    %rcx, %r8
        andq    $-4, %r8
        je      .Lp_tail
.Lp_loop:
        vmovupd (%rsi,%rax,8), %ymm0    /* p */
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rax,8)
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lp_loop
.Lp_tail:
        cmpq    %rcx, %rax
        jae     .Lp_done
        vmovsd  -128(%rbp), %xmm5
.Lp_tloop:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lp_tloop
.Lp_done:
        vmovsd  -120(%rbp), %xmm0
        vmovsd  %xmm0, -96(%rbp)        /* rr = new_rr */
        jmp     .Literate

.Lstore_rr:
        vmovsd  -120(%rbp), %xmm0
        vmovsd  %xmm0, -96(%rbp)

.Lfinish:
        vmovsd  -96(%rbp), %xmm0
        vzeroupper
        addq    $160, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ---------------------------------------------------------------- */
/*  stencil_apply:   out[.] = 6*in[.] - sum of 6 neighbours         */
/*                                                                  */
/*  inputs:  %r8 = in pointer, %r9 = out pointer                    */
/*           grid dims read from the caller's frame via %rbp        */
/*  clobbers: rax,rcx,rdx,rsi,rdi,r10,r11,rbx,r12,r13,r14, xmm/ymm  */
/*  preserves: r8, r9, r15, rbp                                     */
/*                                                                  */
/*  This is a local helper reached by `call`; it is not a separate   */
/*  external function (no PLT, no ABI boundary) and uses the         */
/*  caller's %rbp frame for the dimensions.                         */
/* ---------------------------------------------------------------- */
        .type   stencil_apply, @function
stencil_apply:
        pushq   %r8
        pushq   %r9
        pushq   %r15

        movq    -8(%rbp),  %r12         /* nx  */
        movq    -16(%rbp), %r13         /* ny  */
        movq    -24(%rbp), %r14         /* nz  */
        movq    -88(%rbp), %r15         /* nyz */

        /* constant 6.0 in ymm6 */
        movq    $0x4018000000000000, %rax
        movq    %rax, -136(%rbp)
        vbroadcastsd -136(%rbp), %ymm6

        xorq    %rbx, %rbx              /* i = 0 */
.Lsi:
        xorq    %r10, %r10              /* j = 0 */
.Lsj:
        /* base index  base = (i*ny + j)*nz  */
        movq    %rbx, %rax
        imulq   %r13, %rax
        addq    %r10, %rax
        imulq   %r14, %rax              /* rax = base */

        leaq    (%r8,%rax,8), %rsi      /* in  + base  (centre row)  */
        leaq    (%r9,%rax,8), %rdi      /* out + base                */

        /* ---- compute pointers for the four "plane/line" neighbours.
                If a neighbour is outside the grid we point it at the
                zero row (zrow) which we build on the stack... instead
                we use masks: use pointer to centre and a 0/-1 flag.
                Simpler: use separate accumulate steps guarded by
                branches (the branch is per (i,j) line, not per point). */

        /* start: acc = 6*centre  - (z neighbours) */

        /* ---- main vector loop over k ---- */
        movq    %r14, %rcx
        andq    $-4, %rcx               /* vector count */
        xorq    %rdx, %rdx              /* k = 0 */

        /* Set up neighbour pointers; invalid ones -> NULL marker 0 */
        /* i-1 */
        movq    %rsi, %r11
        subq    %r15, %r11
        shlq    $3, %r15                /* careful: keep nyz in bytes */
        /* undo: we need nyz both as element and byte count */
        shrq    $3, %r15
        testq   %rbx, %rbx
        jne     1f
        xorq    %r11, %r11
1:      movq    %r11, -144(%rbp)        /* ptr(i-1) or 0 */

        /* i+1 */
        movq    %rsi, %r11
        leaq    (%r11,%r15,8), %r11
        leaq    1(%rbx), %rax
        cmpq    %r12, %rax
        jl      2f
        xorq    %r11, %r11
2:      movq    %r11, -152(%rbp)        /* ptr(i+1) or 0 */

        /* j-1 */
        movq    %rsi, %r11
        movq    %r14, %rax
        shlq    $3, %rax                /* nz*8 */
        subq    %rax, %r11
        testq   %r10, %r10
        jne     3f
        xorq    %r11, %r11
3:      movq    %r11, -160(%rbp)        /* ptr(j-1) or 0 */

        /* j+1 */
        movq    %rsi, %r11
        movq    %r14, %rax
        shlq    $3, %rax
        addq    %rax, %r11
        leaq    1(%r10), %rax
        cmpq    %r13, %rax
        jl      4f
        xorq    %r11, %r11
4:      /* ptr(j+1) or 0  -> keep in %r11 for now, store below */

        /* We need more stack slots; reuse area below -160 */
        movq    %r11, -168(%rbp)

        testq   %rcx, %rcx
        je      .Lsk_tail

.Lsk_vec:
        /* acc = 6*centre */
        vmovupd (%rsi,%rdx,8), %ymm0
        vmulpd  %ymm6, %ymm0, %ymm0

        /* z-1 neighbour: shift of centre row by -1 element.
           For k>=1 in-range; element k=0 uses in[base-1] which is
           outside -> treat as 0. Handle by loading unaligned at
           (k-1) when k>=1, else build with insert. */
        testq   %rdx, %rdx
        jne     .Lzm_fast
        /* k == 0 block: lanes are k=0..3; z-1 values = 0, c0, c1, c2 */
        vmovupd (%rsi), %ymm1           /* c0 c1 c2 c3 */
        /* shift right by one double across 256 bits:
           permute to get [x c0 c1 c2] */
        vperm2f128 $0x08, %ymm1, %ymm1, %ymm2   /* [0,0, c0,c1] low=0 */
        vshufpd $0x05, %ymm2, %ymm2, %ymm2      /* unused helper */
        /* Simpler & safe: use permute4x64 then zero lane 0 */
        vpermpd $0x90, %ymm1, %ymm2     /* [c0 c0 c1 c2] */
        vxorpd  %ymm3, %ymm3, %ymm3
        vblendpd $0x01, %ymm3, %ymm2, %ymm2     /* [0 c0 c1 c2] */
        vsubpd  %ymm2, %ymm0, %ymm0
        jmp     .Lzm_done
.Lzm_fast:
        vmovupd -8(%rsi,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
.Lzm_done:

        /* z+1 neighbour: elements k+1..k+4.  Valid while k+4 <= nz-1,
           i.e. k+4 < nz.  Otherwise the last lane(s) may read out of
           the row; handle the final vector block specially. */
        leaq    4(%rdx), %rax
        cmpq    %r14, %rax
        jge     .Lzp_edge
        vmovupd 8(%rsi,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
        jmp     .Lzp_done
.Lzp_edge:
        /* k+4 == nz (since k is a multiple of 4 and k+4<=nz):
           lanes give c[k+1],c[k+2],c[k+3], 0 */
        vmovupd (%rsi,%rdx,8), %ymm1    /* c[k..k+3] */
        vpermpd $0x39, %ymm1, %ymm2     /* [c1 c2 c3 c0] */
        vxorpd  %ymm3, %ymm3, %ymm3
        vblendpd $0x08, %ymm3, %ymm2, %ymm2 /* zero top lane */
        vsubpd  %ymm2, %ymm0, %ymm0
.Lzp_done:

        /* i-1 */
        movq    -144(%rbp), %r11
        testq   %r11, %r11
        je      5f
        vmovupd (%r11,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
5:
        /* i+1 */
        movq    -152(%rbp), %r11
        testq   %r11, %r11
        je      6f
        vmovupd (%r11,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
6:
        /* j-1 */
        movq    -160(%rbp), %r11
        testq   %r11, %r11
        je      7f
        vmovupd (%r11,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
7:
        /* j+1 */
        movq    -168(%rbp), %r11
        testq   %r11, %r11
        je      8f
        vmovupd (%r11,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
8:
        vmovupd %ymm0, (%rdi,%rdx,8)
        addq    $4, %rdx
        cmpq    %rcx, %rdx
        jb      .Lsk_vec

.Lsk_tail:
        cmpq    %r14, %rdx
        jae     .Lsk_end
.Lsk_sc:
        /* scalar point k = rdx */
        vmovsd  (%rsi,%rdx,8), %xmm0
        vmovsd  .Lsix(%rip), %xmm7
        vmulsd  %xmm7, %xmm0, %xmm0

        /* z-1 */
        testq   %rdx, %rdx
        je      11f
        vmovsd  -8(%rsi,%rdx,8), %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
11:
        /* z+1 */
        leaq    1(%rdx), %rax
        cmpq    %r14, %rax
        jge     12f
        vmovsd  8(%rsi,%rdx,8), %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
12:
        movq    -144(%rbp), %r11
        testq   %r11, %r11
        je      13f
        vmovsd  (%r11,%rdx,8), %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
13:
        movq    -152(%rbp), %r11
        testq   %r11, %r11
        je      14f
        vmovsd  (%r11,%rdx,8), %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
14:
        movq    -160(%rbp), %r11
        testq   %r11, %r11
        je      15f
        vmovsd  (%r11,%rdx,8), %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
15:
        movq    -168(%rbp), %r11
        testq   %r11, %r11
        je      16f
        vmovsd  (%r11,%rdx,8), %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
16:
        vmovsd  %xmm0, (%rdi,%rdx,8)
        incq    %rdx
        cmpq    %r14, %rdx
        jb      .Lsk_sc

.Lsk_end:
        incq    %r10
        cmpq    %r13, %r10
        jb      .Lsj

        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Lsi

        popq    %r15
        popq    %r9
        popq    %r8
        ret
        .size   stencil_apply, .-stencil_apply
        .size   cg, .-cg

        .section .rodata
        .align  8
.Lsix:
        .quad   0x4018000000000000      /* 6.0 */
