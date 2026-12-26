/* =========================================================================
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Conjugate gradient for the 7 point stencil
 *      A(u)[i,j,k] = 6*u[i,j,k] - (in-grid neighbours deleted when outside),
 *  point (i,j,k) stored at index (i*ny + j)*nz + k,  N = nx*ny*nz.
 *
 *  work (3*N doubles) is scratch:  r = work, p = work+N, q = work+2*N.
 *
 *  GNU as, AT&T syntax, x86-64 System V AMD64 ABI (Linux), AVX / AVX2.
 *  No external function is called.
 * ========================================================================= */

        .text

/* ---------------------------------------------------------------------
 *  SUB1 D, S, N :  for (i = 0; i < N; ++i)  D[i] -= S[i];
 *  D, S, N are registers; they are all clobbered.
 * --------------------------------------------------------------------- */
        .macro  SUB1 D, S, N
        testq   \N, \N
        jle     9f
        cmpq    $4, \N
        jb      1f
0:      vmovupd 0(\D), %ymm0
        vmovupd 0(\S), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 0(\D)
        addq    $32, \D
        addq    $32, \S
        subq    $4, \N
        cmpq    $4, \N
        jae     0b
1:      testq   \N, \N
        jle     9f
2:      vmovsd  0(\D), %xmm0
        vmovsd  0(\S), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, 0(\D)
        addq    $8, \D
        addq    $8, \S
        decq    \N
        jg      2b
9:
        .endm

/* ---------------------------------------------------------------------
 *  SUB2 D, S1, S2, N :  for (i = 0; i < N; ++i)  D[i] -= S1[i] + S2[i];
 * --------------------------------------------------------------------- */
        .macro  SUB2 D, S1, S2, N
        testq   \N, \N
        jle     9f
        cmpq    $4, \N
        jb      1f
0:      vmovupd 0(\D), %ymm0
        vmovupd 0(\S1), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd 0(\S2), %ymm2
        vsubpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, 0(\D)
        addq    $32, \D
        addq    $32, \S1
        addq    $32, \S2
        subq    $4, \N
        cmpq    $4, \N
        jae     0b
1:      testq   \N, \N
        jle     9f
2:      vmovsd  0(\D), %xmm0
        vmovsd  0(\S1), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  0(\S2), %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, 0(\D)
        addq    $8, \D
        addq    $8, \S1
        addq    $8, \S2
        decq    \N
        jg      2b
9:
        .endm

/* ---------------------------------------------------------------------
 *  DOT A, B, N :  %xmm0 = sum of A[i]*B[i],  i = 0 .. N-1
 *
 *  The products are formed 4 at a time, but they are added to a single
 *  accumulator in exactly the ascending order of the index, so the result
 *  is the same as a naive loop "s += A[i]*B[i]".
 *
 *  A, B, N are registers; they are all clobbered.
 *  clobbers ymm0-3, xmm0-3, xmm9
 * --------------------------------------------------------------------- */
        .macro  DOT A, B, N
        vxorpd  %ymm9, %ymm9, %ymm9              /* acc = 0.0 */
        cmpq    $4, \N
        jb      1f
0:      vmovupd 0(\A), %ymm0
        vmovupd 0(\B), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0              /* p0 p1 p2 p3 */
        vextractf128 $1, %ymm0, %xmm2            /* p2 p3       */
        vaddsd  %xmm0, %xmm9, %xmm9              /* + p0 */
        vpermilpd $1, %xmm0, %xmm3               /* p1 p0 */
        vaddsd  %xmm3, %xmm9, %xmm9              /* + p1 */
        vaddsd  %xmm2, %xmm9, %xmm9              /* + p2 */
        vpermilpd $1, %xmm2, %xmm3               /* p3 p2 */
        vaddsd  %xmm3, %xmm9, %xmm9              /* + p3 */
        addq    $32, \A
        addq    $32, \B
        subq    $4, \N
        cmpq    $4, \N
        jae     0b
1:      testq   \N, \N
        jle     2f
3:      vmovsd  0(\A), %xmm0
        vmovsd  0(\B), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm9, %xmm9
        addq    $8, \A
        addq    $8, \B
        decq    \N
        jg      3b
2:      vmovapd %xmm9, %xmm0
        .endm

/* ---------------------------------------------------------------------
 *  AXPYADD D, S, N :  D[i] += s * S[i]
 *  AXPYSUB D, S, N :  D[i] -= s * S[i]
 *  s must already be broadcast into %ymm3 (low lane in %xmm3).
 *  D, S, N are registers; they are all clobbered.
 * --------------------------------------------------------------------- */
        .macro  AXPYADD D, S, N
        cmpq    $4, \N
        jb      1f
0:      vmovupd 0(\S), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd 0(\D), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, 0(\D)
        addq    $32, \D
        addq    $32, \S
        subq    $4, \N
        cmpq    $4, \N
        jae     0b
1:      testq   \N, \N
        jle     9f
2:      vmovsd  0(\S), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  0(\D), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, 0(\D)
        addq    $8, \D
        addq    $8, \S
        decq    \N
        jg      2b
9:
        .endm

        .macro  AXPYSUB D, S, N
        cmpq    $4, \N
        jb      1f
0:      vmovupd 0(\S), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd 0(\D), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, 0(\D)
        addq    $32, \D
        addq    $32, \S
        subq    $4, \N
        cmpq    $4, \N
        jae     0b
1:      testq   \N, \N
        jle     9f
2:      vmovsd  0(\S), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  0(\D), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, 0(\D)
        addq    $8, \D
        addq    $8, \S
        decq    \N
        jg      2b
9:
        .endm

/* ---------------------------------------------------------------------
 *  APPLY U, W :  W[p] = 6*U[p] - (in-grid neighbours of p)
 *
 *  required grid constants :  %r12 = nx, %r13 = ny, %r14 = nz, %r15 = ny*nz
 *  U must be %r8, W must be %r9  (they are clobbered and reloaded).
 *
 *  clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11,
 *            ymm0-3 / xmm0-3, ymm15
 * --------------------------------------------------------------------- */
        .macro  APPLY U, W

        /* ---------------- pass 1 : k direction (contiguous) --------- */
        vbroadcastsd .LC6(%rip), %ymm15
        movq    \U, %rsi
        movq    \W, %rdi
        movq    %r12, %r10
        imulq   %r13, %r10                      /* number of k-lines */

L\@_line:
        movq    %r14, %rcx
        cmpq    $2, %rcx
        jb      L\@_one

        /* k = 0 : w[0] = 6*u[0] - u[1] */
        vmovsd  0(%rsi), %xmm0
        vmulsd  .LC6(%rip), %xmm0, %xmm0
        vmovsd  8(%rsi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdi)

        /* 1 <= k <= nz-2 :  w[k] = 6*u[k] - u[k-1] - u[k+1] */
        leaq    -2(%r14), %rcx
        testq   %rcx, %rcx
        jle     L\@_last
        leaq    8(%rsi), %rdx                   /* &u[1] */
        leaq    8(%rdi), %rax                   /* &w[1] */
        cmpq    $4, %rcx
        jb      L\@_mt
L\@_mv:
        vmovupd -8(%rdx), %ymm1
        vmovupd 0(%rdx), %ymm2
        vmovupd 8(%rdx), %ymm3
        vmulpd  %ymm15, %ymm2, %ymm0
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, 0(%rax)
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     L\@_mv
L\@_mt:
        testq   %rcx, %rcx
        jle     L\@_last
L\@_ms:
        vmovsd  0(%rdx), %xmm2
        vmulsd  .LC6(%rip), %xmm2, %xmm0
        vmovsd  -8(%rdx), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%rdx), %xmm3
        vsubsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rax)
        addq    $8, %rdx
        addq    $8, %rax
        decq    %rcx
        jg      L\@_ms

        /* k = nz-1 : w = 6*u - u[k-1] */
L\@_last:
        leaq    0(%rsi,%r14,8), %rdx
        leaq    0(%rdi,%r14,8), %rax
        vmovsd  -8(%rdx), %xmm0
        vmulsd  .LC6(%rip), %xmm0, %xmm0
        vmovsd  -16(%rdx), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -8(%rax)
        jmp     L\@_adv

        /* nz == 1 : only the k = 0 point */
L\@_one:
        vmovsd  0(%rsi), %xmm0
        vmulsd  .LC6(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdi)
L\@_adv:
        leaq    0(%rsi,%r14,8), %rsi
        leaq    0(%rdi,%r14,8), %rdi
        decq    %r10
        jg      L\@_line

        /* -------- passes 2 and 3 : j and i directions ---------------
         *  per i-block :
         *    j : middle (ny-2) lines:  w -= u[-n] + u[+n]
         *        first line         :  w -= u[+n]
         *        last line          :  w -= u[-n]
         *    i : whole block        :  w -= u[-B] + u[+B]   (edges elided)
         */
        leaq    0(,%r15,8), %r10                /* B8 = 8*ny*nz */
        leaq    0(,%r14,8), %r11                /* n8 = 8*nz    */
        movq    \U, %r8
        movq    \W, %r9
        movq    %r12, %rax                      /* blocks left */

L\@_blk:
        cmpq    $2, %r13
        jb      L\@_noj

        /* region A : j = 1 .. ny-2 (both j neighbours) */
        movq    %r15, %rcx
        subq    %r14, %rcx
        subq    %r14, %rcx                      /* ny*nz - 2*nz */
        testq   %rcx, %rcx
        jle     L\@_noA
        leaq    0(%r9,%r11), %rdi               /* &w[i,1,0]  */
        movq    %r8, %rsi                       /* &u[i,0,0]  */
        leaq    0(%r8,%r11,2), %rdx             /* &u[i,2,0]  */
        SUB2    %rdi, %rsi, %rdx, %rcx
L\@_noA:
        /* region B : j = 0 ,  w -= u[i,1] */
        movq    %r9, %rdi
        leaq    0(%r8,%r11), %rsi
        movq    %r14, %rcx
        SUB1    %rdi, %rsi, %rcx
        /* region C : j = ny-1 ,  w -= u[i,ny-2] */
        movq    %r9, %rdi
        addq    %r10, %rdi
        subq    %r11, %rdi
        movq    %r8, %rsi
        addq    %r10, %rsi
        subq    %r11, %rsi
        subq    %r11, %rsi
        movq    %r14, %rcx
        SUB1    %rdi, %rsi, %rcx
L\@_noj:

        /* i direction */
        cmpq    $1, %r12
        je      L\@_next
        cmpq    %r12, %rax
        je      L\@_ifirst
        cmpq    $1, %rax
        je      L\@_ilast
        /* interior block : w -= u[i+1] + u[i-1] */
        movq    %r9, %rdi
        movq    %r8, %rsi
        addq    %r10, %rsi
        movq    %r8, %rdx
        subq    %r10, %rdx
        movq    %r15, %rcx
        SUB2    %rdi, %rsi, %rdx, %rcx
        jmp     L\@_next
L\@_ifirst:
        movq    %r9, %rdi
        movq    %r8, %rsi
        addq    %r10, %rsi
        movq    %r15, %rcx
        SUB1    %rdi, %rsi, %rcx
        jmp     L\@_next
L\@_ilast:
        movq    %r9, %rdi
        movq    %r8, %rsi
        subq    %r10, %rsi
        movq    %r15, %rcx
        SUB1    %rdi, %rsi, %rcx
L\@_next:
        addq    %r10, %r8
        addq    %r10, %r9
        decq    %rax
        jg      L\@_blk

        .endm

/* ======================================================================
 *  the exported function
 * ====================================================================== */
        .p2align 4
        .globl  cg
        .type   cg,@function
cg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $112, %rsp

        movq    %rdi, %r12              /* nx  */
        movq    %rsi, %r13              /* ny  */
        movq    %rdx, %r14              /* nz  */
        movq    %rcx, 0(%rsp)           /* iters */
        movq    %r8,  8(%rsp)           /* b   */
        movq    %r9,  16(%rsp)          /* x   */
        movq    160(%rsp), %rax         /* work (7th argument) */
        movq    %rax, 24(%rsp)

        movq    %r13, %r15
        imulq   %r14, %r15              /* B = ny*nz        */
        movq    %r12, %rax
        imulq   %r15, %rax              /* N = nx*ny*nz     */
        movq    %rax, 32(%rsp)

        movq    24(%rsp), %rsi          /* work             */
        movq    %rsi, 40(%rsp)          /* r = work         */
        leaq    0(%rsi,%rax,8), %rdi
        movq    %rdi, 48(%rsp)          /* p = work + N     */
        leaq    0(%rdi,%rax,8), %rdx
        movq    %rdx, 56(%rsp)          /* q = work + 2*N   */

        /* ---------------- q = A(x) ---------------- */
        movq    16(%rsp), %r8
        movq    56(%rsp), %r9
        APPLY   %r8, %r9

        /* ---------------- r = b - A(x) ,  p = r ---------------- */
        movq    32(%rsp), %rcx
        movq    8(%rsp), %rsi           /* b */
        movq    56(%rsp), %rdx          /* q */
        movq    40(%rsp), %rdi          /* r */
        movq    48(%rsp), %r8           /* p */
        cmpq    $4, %rcx
        jb      Linit_s
Linit_v:
        vmovupd 0(%rsi), %ymm0
        vmovupd 0(%rdx), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 0(%rdi)
        vmovupd %ymm0, 0(%r8)
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %rdi
        addq    $32, %r8
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     Linit_v
Linit_s:
        testq   %rcx, %rcx
        jle     Linit_d
Linit_t:
        vmovsd  0(%rsi), %xmm0
        vmovsd  0(%rdx), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdi)
        vmovsd  %xmm0, 0(%r8)
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rdi
        addq    $8, %r8
        decq    %rcx
        jg      Linit_t
Linit_d:

        /* ---------------- rr = r.r ---------------- */
        movq    40(%rsp), %rsi
        movq    %rsi, %rdi
        movq    32(%rsp), %rax
        DOT     %rsi, %rdi, %rax
        vmovsd  %xmm0, 64(%rsp)         /* rr */

        movq    0(%rsp), %rbx           /* iterations left */
Liter:
        testq   %rbx, %rbx
        jle     Ldone

        /* ---------------- q = A(p) ---------------- */
        movq    48(%rsp), %r8
        movq    56(%rsp), %r9
        APPLY   %r8, %r9

        /* ---------------- pq = p.q ---------------- */
        movq    48(%rsp), %rsi
        movq    56(%rsp), %rdi
        movq    32(%rsp), %rax
        DOT     %rsi, %rdi, %rax        /* xmm0 = p.q */

        /* ---------------- alpha = rr / (p.q) ---------------- */
        vmovsd  64(%rsp), %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2     /* alpha */
        vmovsd  %xmm2, 72(%rsp)
        vbroadcastsd 72(%rsp), %ymm3

        /* ---------------- x = x + alpha*p ---------------- */
        movq    16(%rsp), %rdi
        movq    48(%rsp), %rsi
        movq    32(%rsp), %rcx
        AXPYADD %rdi, %rsi, %rcx

        /* ---------------- r = r - alpha*q ---------------- */
        movq    40(%rsp), %rdi
        movq    56(%rsp), %rsi
        movq    32(%rsp), %rcx
        AXPYSUB %rdi, %rsi, %rcx

        /* ---------------- rr_new = r.r ---------------- */
        movq    40(%rsp), %rsi
        movq    %rsi, %rdi
        movq    32(%rsp), %rax
        DOT     %rsi, %rdi, %rax        /* xmm0 = rr_new */
        vmovsd  %xmm0, 80(%rsp)

        /* ---------------- beta = rr_new / rr ---------------- */
        vmovsd  64(%rsp), %xmm2         /* rr */
        vdivsd  %xmm2, %xmm0, %xmm1     /* beta = rr_new / rr */
        vmovsd  %xmm1, 88(%rsp)
        vbroadcastsd 88(%rsp), %ymm2

        /* ---------------- p = r + beta*p ---------------- */
        movq    48(%rsp), %rdi          /* p */
        movq    40(%rsp), %rsi          /* r */
        movq    32(%rsp), %rcx
        cmpq    $4, %rcx
        jb      Lp_s
Lp_v:
        vmovupd 0(%rdi), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd 0(%rsi), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 0(%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     Lp_v
Lp_s:
        testq   %rcx, %rcx
        jle     Lp_d
Lp_t:
        vmovsd  0(%rdi), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  0(%rsi), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jg      Lp_t
Lp_d:

        /* ---------------- rr = rr_new ---------------- */
        vmovsd  80(%rsp), %xmm0
        vmovsd  %xmm0, 64(%rsp)

        decq    %rbx
        jmp     Liter

Ldone:
        vmovsd  64(%rsp), %xmm0         /* return rr */
        vzeroupper
        addq    $112, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   cg, .-cg

        .section .rodata
        .align  8
.LC6:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
