/* call-id: 490353 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)

   Conjugate gradient for the 7-point Laplacian on an nx x ny x nz grid
   with zero Dirichlet boundary conditions.

   work layout:
     work          -> r   (n doubles)
     work +   n    -> p   (n doubles)
     work + 2*n    -> Ap  (n doubles)
*/

        .text
        .globl  cg
        .type   cg, @function

/* ------------------------------------------------------------------ */
/*  Stack frame, all offsets relative to %rbp, 320 bytes reserved.    */
/*                                                                    */
/*    -8   nx                                                         */
/*   -16   ny                                                         */
/*   -24   nz                                                         */
/*   -32   iters                                                      */
/*   -40   b                                                          */
/*   -48   x                                                          */
/*   -56   r                                                          */
/*   -64   p                                                          */
/*   -72   Ap                                                         */
/*   -80   n     = nx*ny*nz                                           */
/*   -88   nyz   = ny*nz                                              */
/*   -96   rr        (double)                                         */
/*  -104   alpha     (double)                                         */
/*  -112   pAp       (double)                                         */
/*  -120   new_rr    (double)                                         */
/*  -128   beta      (double)                                         */
/*  -136   six       (double 6.0)                                     */
/*  -144   ptr(i-1) or 0                                              */
/*  -152   ptr(i+1) or 0                                              */
/*  -160   ptr(j-1) or 0                                              */
/*  -168   ptr(j+1) or 0                                              */
/*  -176   saved in  pointer for stencil                              */
/*  -184   saved out pointer for stencil                              */
/*  -192   stencil return address                                     */
/*  -200   saved iteration counter                                    */
/*  -208 .. -320  spare                                               */
/* ------------------------------------------------------------------ */

cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $360, %rsp              /* plenty of room below the    */
                                        /* pushed registers            */

        movq    %rdi, -8(%rbp)          /* nx    */
        movq    %rsi, -16(%rbp)         /* ny    */
        movq    %rdx, -24(%rbp)         /* nz    */
        movq    %rcx, -32(%rbp)         /* iters */
        movq    %r8,  -40(%rbp)         /* b     */
        movq    %r9,  -48(%rbp)         /* x     */

        movq    16(%rbp), %r10          /* work  */

        /* nyz = ny*nz ; n = nx*nyz */
        movq    %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, -88(%rbp)         /* nyz */
        imulq   %rdi, %rax
        movq    %rax, -80(%rbp)         /* n   */

        /* r = work, p = work + n, Ap = work + 2n */
        movq    %r10, -56(%rbp)
        leaq    (%r10,%rax,8), %r11
        movq    %r11, -64(%rbp)
        leaq    (%r11,%rax,8), %r11
        movq    %r11, -72(%rbp)

        /* 6.0 constant in the frame */
        movabsq $0x4018000000000000, %rax
        movq    %rax, -136(%rbp)

/* ------------------- r = A x,  then r = b - r --------------------- */
        movq    -48(%rbp), %rax
        movq    %rax, -176(%rbp)        /* in  = x */
        movq    -56(%rbp), %rax
        movq    %rax, -184(%rbp)        /* out = r */
        call    stencil_apply

        /* r = b - r ; p = r ; rr = r.r */
        movq    -40(%rbp), %rsi         /* b */
        movq    -56(%rbp), %rdi         /* r */
        movq    -64(%rbp), %rdx         /* p */
        movq    -80(%rbp), %rcx         /* n */
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rax, %rax
        movq    %rcx, %r8
        andq    $-4, %r8
        testq   %r8, %r8
        je      .Linit_tail
.Linit_loop:
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd (%rdi,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0     /* b - A x */
        vmovupd %ymm0, (%rdi,%rax,8)
        vmovupd %ymm0, (%rdx,%rax,8)
        vmulpd  %ymm0, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Linit_loop
.Linit_tail:
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        cmpq    %rcx, %rax
        jae     .Linit_done
.Linit_tloop:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmovsd  (%rdi,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        vmovsd  %xmm0, (%rdx,%rax,8)
        vmulsd  %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Linit_tloop
.Linit_done:
        vmovsd  %xmm4, -96(%rbp)        /* rr */

/* ----------------------- main CG loop ---------------------------- */
        movq    -32(%rbp), %rax
        movq    %rax, -200(%rbp)        /* remaining iterations */
        testq   %rax, %rax
        jle     .Lfinish

.Literate:
        /* Ap = A p */
        movq    -64(%rbp), %rax
        movq    %rax, -176(%rbp)        /* in  = p  */
        movq    -72(%rbp), %rax
        movq    %rax, -184(%rbp)        /* out = Ap */
        call    stencil_apply

        /* pAp = p . Ap */
        movq    -64(%rbp), %rsi
        movq    -72(%rbp), %rdi
        movq    -80(%rbp), %rcx
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rax, %rax
        movq    %rcx, %r8
        andq    $-4, %r8
        testq   %r8, %r8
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
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot_tloop
.Ldot_done:
        vmovsd  %xmm4, -112(%rbp)       /* pAp */

        /* alpha = rr / pAp */
        vmovsd  -96(%rbp), %xmm0
        vdivsd  -112(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, -104(%rbp)
        vbroadcastsd -104(%rbp), %ymm5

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
        testq   %r8, %r8
        je      .Lupd_tail
.Lupd_loop:
        vmovupd (%rsi,%rax,8), %ymm0    /* p */
        vmovupd (%rbx,%rax,8), %ymm1    /* x */
        vmulpd  %ymm5, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rbx,%rax,8)

        vmovupd (%r11,%rax,8), %ymm0    /* Ap */
        vmovupd (%rdi,%rax,8), %ymm1    /* r  */
        vmulpd  %ymm5, %ymm0, %ymm2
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
        vmovsd  (%rbx,%rax,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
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
        vmovsd  %xmm4, -120(%rbp)       /* new_rr */

        /* done with all iterations? then skip the p update */
        movq    -200(%rbp), %rax
        decq    %rax
        movq    %rax, -200(%rbp)
        testq   %rax, %rax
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
        testq   %r8, %r8
        je      .Lp_tail
.Lp_loop:
        vmovupd (%rsi,%rax,8), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd (%rdi,%rax,8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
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
        vmovsd  (%rdi,%rax,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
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
        addq    $360, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg

/* ------------------------------------------------------------------ */
/*  stencil_apply                                                     */
/*                                                                    */
/*  Local helper (not an ABI function, no external calls).            */
/*  Inputs read from the cg frame:                                    */
/*      -176(%rbp)  input  vector pointer                             */
/*      -184(%rbp)  output vector pointer                             */
/*      -8/-16/-24  nx, ny, nz ;  -88 nyz ;  -136 constant 6.0        */
/*                                                                    */
/*  out[i,j,k] = 6*in[i,j,k] - sum of the six in-grid neighbours.     */
/*                                                                    */
/*  Clobbers rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11,rbx,r12,r13,r14 and    */
/*  the vector registers.  All of those are either scratch or are     */
/*  saved/restored by cg itself, so the ABI is respected.             */
/* ------------------------------------------------------------------ */
        .type   stencil_apply, @function
stencil_apply:
        popq    %rax
        movq    %rax, -192(%rbp)        /* stash return address */

        movq    -176(%rbp), %r8         /* in  */
        movq    -184(%rbp), %r9         /* out */

        movq    -8(%rbp),  %r12         /* nx  */
        movq    -16(%rbp), %r13         /* ny  */
        movq    -24(%rbp), %r14         /* nz  */

        vbroadcastsd -136(%rbp), %ymm6  /* 6.0 */

        xorq    %rbx, %rbx              /* i = 0 */
.Lsi:
        xorq    %r10, %r10              /* j = 0 */
.Lsj:
        /* base = (i*ny + j)*nz */
        movq    %rbx, %rax
        imulq   %r13, %rax
        addq    %r10, %rax
        imulq   %r14, %rax

        leaq    (%r8,%rax,8), %rsi      /* in  + base */
        leaq    (%r9,%rax,8), %rdi      /* out + base */

        /* ---- neighbour row pointers, 0 means "outside the grid" ---- */

        /* i-1 : in + base - nyz */
        xorq    %r11, %r11
        testq   %rbx, %rbx
        je      1f
        movq    -88(%rbp), %rax         /* nyz */
        movq    %rsi, %r11
        subq    %rax, %r11
        subq    %rax, %r11
        subq    %rax, %r11
        subq    %rax, %r11
        subq    %rax, %r11
        subq    %rax, %r11
        subq    %rax, %r11
        subq    %rax, %r11              /* 8 * nyz bytes back */
1:      movq    %r11, -144(%rbp)

        /* i+1 : in + base + nyz */
        xorq    %r11, %r11
        leaq    1(%rbx), %rax
        cmpq    %r12, %rax
        jge     2f
        movq    -88(%rbp), %rax
        leaq    (%rsi,%rax,8), %r11
2:      movq    %r11, -152(%rbp)

        /* j-1 : in + base - nz */
        xorq    %r11, %r11
        testq   %r10, %r10
        je      3f
        movq    %r14, %rax
        shlq    $3, %rax
        movq    %rsi, %r11
        subq    %rax, %r11
3:      movq    %r11, -160(%rbp)

        /* j+1 : in + base + nz */
        xorq    %r11, %r11
        leaq    1(%r10), %rax
        cmpq    %r13, %rax
        jge     4f
        leaq    (%rsi,%r14,8), %r11
4:      movq    %r11, -168(%rbp)

        /* ---------------- loop over k ---------------- */
        movq    %r14, %rcx
        andq    $-4, %rcx               /* number of full vectors * 4 */
        xorq    %rdx, %rdx              /* k = 0 */
        testq   %rcx, %rcx
        je      .Lsk_tail

.Lsk_vec:
        /* acc = 6 * centre */
        vmovupd (%rsi,%rdx,8), %ymm1    /* c[k..k+3] */
        vmulpd  %ymm6, %ymm1, %ymm0

        /* ---- k-1 neighbour ---- */
        testq   %rdx, %rdx
        jne     .Lzm_fast
        /* k == 0: want [0, c0, c1, c2] */
        vpermpd $0x90, %ymm1, %ymm2     /* [c0, c0, c1, c2] */
        vxorpd  %ymm3, %ymm3, %ymm3
        vblendpd $0x01, %ymm3, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
        jmp     .Lzm_done
.Lzm_fast:
        vmovupd -8(%rsi,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
.Lzm_done:

        /* ---- k+1 neighbour ---- */
        leaq    4(%rdx), %rax
        cmpq    %r14, %rax
        jge     .Lzp_edge
        vmovupd 8(%rsi,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
        jmp     .Lzp_done
.Lzp_edge:
        /* k+4 == nz : want [c1, c2, c3, 0] */
        vpermpd $0x39, %ymm1, %ymm2     /* [c1, c2, c3, c0] */
        vxorpd  %ymm3, %ymm3, %ymm3
        vblendpd $0x08, %ymm3, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
.Lzp_done:

        movq    -144(%rbp), %r11
        testq   %r11, %r11
        je      5f
        vmovupd (%r11,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
5:
        movq    -152(%rbp), %r11
        testq   %r11, %r11
        je      6f
        vmovupd (%r11,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
6:
        movq    -160(%rbp), %r11
        testq   %r11, %r11
        je      7f
        vmovupd (%r11,%rdx,8), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
7:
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
        vmovsd  (%rsi,%rdx,8), %xmm0
        vmulsd  -136(%rbp), %xmm0, %xmm0

        /* k-1 */
        testq   %rdx, %rdx
        je      11f
        vmovsd  -8(%rsi,%rdx,8), %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
11:
        /* k+1 */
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

        movq    -192(%rbp), %rax
        jmp     *%rax
        .size   stencil_apply, .-stencil_apply
