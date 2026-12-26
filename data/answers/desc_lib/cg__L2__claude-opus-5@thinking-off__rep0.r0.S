/* call-id: 903026 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)

   Conjugate gradient for the 7-point Laplacian, zero Dirichlet BC.

   work layout (n = nx*ny*nz doubles each):
     [0,  n)  = r
     [n, 2n)  = p
     [2n,3n)  = Ap   (also holds A*x0 initially)
*/

        .text
        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $88, %rsp

/* frame (offsets from %rsp):
     0 : work      8 : b        16 : x       24 : iters
    32 : rr       40 : alpha    48 : beta    56 : ptr i-1
    64 : ptr i+1  72 : scratch  80 : nbytes-copy
   incoming stack arg `work` is at 88 + 48 + 8 = 144(%rsp)
*/
        movq    144(%rsp), %rax
        movq    %rax, 0(%rsp)           /* work */
        movq    %r8,  8(%rsp)           /* b */
        movq    %r9, 16(%rsp)           /* x */
        movq    %rcx, 24(%rsp)          /* iters */

        movq    %rdi, %rbx              /* nx */
        movq    %rsi, %rbp              /* ny */
        movq    %rdx, %r14              /* nz */

        movq    %rbx, %rax
        imulq   %rbp, %rax
        imulq   %r14, %rax
        movq    %rax, %r15              /* n = nx*ny*nz */

        movq    %r15, %rax
        shlq    $3, %rax
        movq    %rax, 80(%rsp)          /* nbytes = 8n */

/* ---------------- Ap-slot = A * x0 ---------------- */
        movq    16(%rsp), %r12          /* src = x */
        movq    0(%rsp), %r13
        movq    80(%rsp), %rax
        leaq    (%r13,%rax,2), %r13     /* dst = work + 2n */
        call    .Llaplace

/* ---------------- r = b - A x0 ; p = r ; rr = r.r ---------------- */
        movq    0(%rsp), %rdi           /* r */
        movq    80(%rsp), %rax
        leaq    (%rdi,%rax), %rsi       /* p */
        leaq    (%rdi,%rax,2), %r10     /* Ap = A x0 */
        movq    8(%rsp), %r8            /* b */

        xorq    %rcx, %rcx
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        movq    %r15, %rax
        andq    $-4, %rax
        je      .Linit_tail
.Linit_loop4:
        vmovupd (%r8,%rcx,8), %ymm0
        vsubpd  (%r10,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)
        vmovupd %ymm0, (%rsi,%rcx,8)
        vmulpd  %ymm0, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Linit_loop4
.Linit_tail:
        cmpq    %r15, %rcx
        jae     .Linit_done
.Linit_loop1:
        vmovsd  (%r8,%rcx,8), %xmm0
        vsubsd  (%r10,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        vmovsd  %xmm0, (%rsi,%rcx,8)
        vmulsd  %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm5, %xmm5
        incq    %rcx
        cmpq    %r15, %rcx
        jb      .Linit_loop1
.Linit_done:
        vextractf128 $1, %ymm4, %xmm0
        vaddpd  %xmm0, %xmm4, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, 32(%rsp)         /* rr */

        cmpq    $0, 24(%rsp)
        jle     .Lfinish

/* ---------------- main CG loop ---------------- */
.Lmain_loop:
        /* guard against rr == 0 (converged) */
        vmovsd  32(%rsp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        jp      .Lgo
        je      .Lfinish
.Lgo:
        /* Ap = A * p */
        movq    80(%rsp), %rax
        movq    0(%rsp), %r12
        addq    %rax, %r12              /* src = p */
        movq    0(%rsp), %r13
        leaq    (%r13,%rax,2), %r13     /* dst = Ap */
        call    .Llaplace

        /* pAp = p . Ap */
        movq    80(%rsp), %rax
        movq    0(%rsp), %rsi
        addq    %rax, %rsi              /* p */
        movq    0(%rsp), %r10
        leaq    (%r10,%rax,2), %r10     /* Ap */

        xorq    %rcx, %rcx
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        movq    %r15, %rax
        andq    $-4, %rax
        je      .Ldot_tail
.Ldot_loop4:
        vmovupd (%rsi,%rcx,8), %ymm0
        vmulpd  (%r10,%rcx,8), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Ldot_loop4
.Ldot_tail:
        cmpq    %r15, %rcx
        jae     .Ldot_done
.Ldot_loop1:
        vmovsd  (%rsi,%rcx,8), %xmm0
        vmulsd  (%r10,%rcx,8), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm5, %xmm5
        incq    %rcx
        cmpq    %r15, %rcx
        jb      .Ldot_loop1
.Ldot_done:
        vextractf128 $1, %ymm4, %xmm0
        vaddpd  %xmm0, %xmm4, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0     /* pAp */

        /* alpha = rr / pAp */
        vmovsd  32(%rsp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm2
        vmovsd  %xmm2, 40(%rsp)

        /* x += alpha*p ; r -= alpha*Ap ; rr_new = r.r */
        movq    16(%rsp), %rdi          /* x */
        movq    0(%rsp), %r8            /* r */
        movq    80(%rsp), %rax
        leaq    (%r8,%rax), %rsi        /* p */
        leaq    (%r8,%rax,2), %r10      /* Ap */
        vbroadcastsd 40(%rsp), %ymm3

        xorq    %rcx, %rcx
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        movq    %r15, %rax
        andq    $-4, %rax
        je      .Lupd_tail
.Lupd_loop4:
        vmovupd (%rsi,%rcx,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  (%rdi,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)

        vmovupd (%r10,%rcx,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%r8,%rcx,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%rcx,8)
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lupd_loop4
.Lupd_tail:
        cmpq    %r15, %rcx
        jae     .Lupd_done
        vmovsd  40(%rsp), %xmm3
.Lupd_loop1:
        vmovsd  (%rsi,%rcx,8), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vaddsd  (%rdi,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)

        vmovsd  (%r10,%rcx,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vmovsd  (%r8,%rcx,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rcx,8)
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5

        incq    %rcx
        cmpq    %r15, %rcx
        jb      .Lupd_loop1
.Lupd_done:
        vextractf128 $1, %ymm4, %xmm0
        vaddpd  %xmm0, %xmm4, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0     /* rr_new */

        /* beta = rr_new / rr ; rr = rr_new */
        vmovsd  32(%rsp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm2, 48(%rsp)
        vmovsd  %xmm0, 32(%rsp)

        decq    24(%rsp)
        je      .Lfinish

        /* p = r + beta*p */
        movq    0(%rsp), %r8
        movq    80(%rsp), %rax
        leaq    (%r8,%rax), %rsi
        vbroadcastsd 48(%rsp), %ymm3
        xorq    %rcx, %rcx
        movq    %r15, %rax
        andq    $-4, %rax
        je      .Lp_tail
.Lp_loop4:
        vmovupd (%rsi,%rcx,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  (%r8,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rcx,8)
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lp_loop4
.Lp_tail:
        cmpq    %r15, %rcx
        jae     .Lp_done
        vmovsd  48(%rsp), %xmm3
.Lp_loop1:
        vmovsd  (%rsi,%rcx,8), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vaddsd  (%r8,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rcx,8)
        incq    %rcx
        cmpq    %r15, %rcx
        jb      .Lp_loop1
.Lp_done:
        jmp     .Lmain_loop

.Lfinish:
        vmovsd  32(%rsp), %xmm0
        vzeroupper
        addq    $88, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ------------------------------------------------------------------
   .Llaplace :  dst = A * src
     in : %r12 = src, %r13 = dst
     uses nx=%rbx ny=%rbp nz=%r14 n=%r15 (all preserved)
     %r12/%r13 preserved; clobbers rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11,
     xmm0-xmm3, and frame slots 56/64/72.
   ------------------------------------------------------------------ */
.Llaplace:
        movq    %r14, %r9               /* sj = nz (elements) */
        movq    %rbp, %r8
        imulq   %r14, %r8               /* si = ny*nz (elements) */
        shlq    $3, %r9                 /* sj in bytes */
        shlq    $3, %r8                 /* si in bytes */

        xorq    %rax, %rax              /* i = 0 */
.Llap_i:
        xorq    %rdx, %rdx              /* j = 0 */
.Llap_j:
        /* byte offset of (i,j,0) */
        movq    %rax, %rcx
        imulq   %rbp, %rcx
        addq    %rdx, %rcx
        imulq   %r14, %rcx
        shlq    $3, %rcx

        leaq    (%r12,%rcx), %rsi       /* src pencil */
        leaq    (%r13,%rcx), %rdi       /* dst pencil */

        /* i-1 plane pointer (0 if outside) */
        xorq    %r10, %r10
        testq   %rax, %rax
        je      .Llap_no_im
        leaq    (%rsi), %r10
        subq    %r8, %r10
.Llap_no_im:
        movq    %r10, 56(%rsp)

        /* i+1 plane pointer (0 if outside) */
        xorq    %r10, %r10
        leaq    1(%rax), %r11
        cmpq    %rbx, %r11
        jae     .Llap_no_ip
        leaq    (%rsi), %r10
        addq    %r8, %r10
.Llap_no_ip:
        movq    %r10, 64(%rsp)

        /* j-1 row pointer */
        xorq    %r10, %r10
        testq   %rdx, %rdx
        je      .Llap_no_jm
        leaq    (%rsi), %r10
        subq    %r9, %r10
.Llap_no_jm:
        /* j+1 row pointer */
        xorq    %r11, %r11
        leaq    1(%rdx), %rcx
        cmpq    %rbp, %rcx
        jae     .Llap_no_jp
        leaq    (%rsi), %r11
        addq    %r9, %r11
.Llap_no_jp:
        movq    %rax, 72(%rsp)          /* save i */

        xorq    %rcx, %rcx              /* k = 0 */
.Llap_k:
        vmovsd  (%rsi,%rcx,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1     /* 2u */
        vaddsd  %xmm1, %xmm1, %xmm2     /* 4u */
        vaddsd  %xmm1, %xmm2, %xmm0     /* 6u */

        testq   %rcx, %rcx
        je      .Llap_skip_km
        vmovsd  -8(%rsi,%rcx,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Llap_skip_km:
        leaq    1(%rcx), %rax
        cmpq    %r14, %rax
        jae     .Llap_skip_kp
        vmovsd  8(%rsi,%rcx,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Llap_skip_kp:
        testq   %r10, %r10
        je      .Llap_skip_jm
        vmovsd  (%r10,%rcx,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Llap_skip_jm:
        testq   %r11, %r11
        je      .Llap_skip_jp
        vmovsd  (%r11,%rcx,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Llap_skip_jp:
        movq    56(%rsp), %rax
        testq   %rax, %rax
        je      .Llap_skip_im
        vmovsd  (%rax,%rcx,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Llap_skip_im:
        movq    64(%rsp), %rax
        testq   %rax, %rax
        je      .Llap_skip_ip
        vmovsd  (%rax,%rcx,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Llap_skip_ip:
        vmovsd  %xmm0, (%rdi,%rcx,8)

        incq    %rcx
        cmpq    %r14, %rcx
        jb      .Llap_k

        movq    72(%rsp), %rax          /* restore i */

        incq    %rdx
        cmpq    %rbp, %rdx
        jb      .Llap_j

        incq    %rax
        cmpq    %rbx, %rax
        jb      .Llap_i
        ret

        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
