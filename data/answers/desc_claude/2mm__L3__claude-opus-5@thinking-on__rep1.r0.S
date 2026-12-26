/* call-id: 886905
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]        (ni x nj)
 *   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]   (ni x nl)
 *
 * Both products are computed with an i-k-j loop order so that the
 * innermost loop is a vectorizable axpy over the j index.  Only
 * SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  mm2
        .type   mm2,@function

mm2:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $80, %rsp

        /* ---- spill all parameters into the local frame ---- */
        mov     %rdi, 0(%rsp)           /* ni  */
        mov     %rsi, 8(%rsp)           /* nj  */
        mov     %rdx, 16(%rsp)          /* nk  */
        mov     %rcx, 24(%rsp)          /* nl  */
        mov     %r8,  32(%rsp)          /* tmp */
        mov     %r9,  40(%rsp)          /* A   */
        mov     136(%rsp), %rax         /* B   */
        mov     %rax, 48(%rsp)
        mov     144(%rsp), %rax         /* C   */
        mov     %rax, 56(%rsp)
        mov     152(%rsp), %rax         /* D   */
        mov     %rax, 64(%rsp)

        vbroadcastsd %xmm0, %ymm15      /* alpha, broadcast */
        vbroadcastsd %xmm1, %ymm14      /* beta,  broadcast */

/* =====================================================================
 * Phase 1:  tmp = alpha * A * B      (A: ni x nk, B: nk x nj)
 * =====================================================================*/
        mov     0(%rsp), %r12           /* i counter = ni            */
        test    %r12, %r12
        jle     .Lphase2

        mov     8(%rsp),  %rsi          /* nj  (inner length)        */
        mov     16(%rsp), %rdx          /* nk  (k count)             */
        mov     32(%rsp), %r13          /* tmp row pointer           */
        mov     40(%rsp), %r14          /* A   row pointer           */
        mov     %rsi, %rdi
        shl     $3, %rdi                /* nj*8 : tmp/B row stride   */
        mov     %rdx, %rcx
        shl     $3, %rcx                /* nk*8 : A row stride       */

.Lp1_i:
        /* ---- zero tmp[i][0..nj-1] ---- */
        mov     %r13, %rax
        mov     %rsi, %r9
        vxorpd  %ymm0, %ymm0, %ymm0
        sub     $4, %r9
        jb      .Lp1z_tail
.Lp1z_loop:
        vmovupd %ymm0, (%rax)
        add     $32, %rax
        sub     $4, %r9
        jae     .Lp1z_loop
.Lp1z_tail:
        add     $4, %r9
        jz      .Lp1z_done
.Lp1z_s:
        vmovsd  %xmm0, (%rax)
        add     $8, %rax
        dec     %r9
        jnz     .Lp1z_s
.Lp1z_done:

        /* ---- k loop ---- */
        mov     %rdx, %r11              /* k counter = nk            */
        mov     48(%rsp), %rbp          /* B row pointer = B         */
        mov     %r14, %r8               /* &A[i][0]                  */
.Lp1_k:
        vbroadcastsd (%r8), %ymm1       /* A[i][k]                   */
        vmulpd  %ymm15, %ymm1, %ymm1    /* s = alpha * A[i][k]       */

        mov     %r13, %rax              /* &tmp[i][0]                */
        mov     %rbp, %r15              /* &B[k][0]                  */
        mov     %rsi, %r9               /* j counter = nj            */

        sub     $8, %r9
        jb      .Lp1j_4
.Lp1j_8:
        vmovupd (%r15), %ymm2
        vmovupd 32(%r15), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rax), %ymm2, %ymm2
        vaddpd  32(%rax), %ymm3, %ymm3
        vmovupd %ymm2, (%rax)
        vmovupd %ymm3, 32(%rax)
        add     $64, %r15
        add     $64, %rax
        sub     $8, %r9
        jae     .Lp1j_8
.Lp1j_4:
        add     $8, %r9
        cmp     $4, %r9
        jb      .Lp1j_1
        vmovupd (%r15), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rax), %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        add     $32, %r15
        add     $32, %rax
        sub     $4, %r9
.Lp1j_1:
        test    %r9, %r9
        jz      .Lp1j_done
.Lp1j_s:
        vmovsd  (%r15), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rax), %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)
        add     $8, %r15
        add     $8, %rax
        dec     %r9
        jnz     .Lp1j_s
.Lp1j_done:
        add     $8, %r8                 /* next A element in row i   */
        add     %rdi, %rbp              /* next row of B             */
        dec     %r11
        jnz     .Lp1_k

        add     %rdi, %r13              /* tmp += nj*8               */
        add     %rcx, %r14              /* A   += nk*8               */
        dec     %r12
        jnz     .Lp1_i

/* =====================================================================
 * Phase 2:  D = beta*D + tmp * C     (tmp: ni x nj, C: nj x nl)
 * =====================================================================*/
.Lphase2:
        mov     0(%rsp), %r12           /* i counter = ni            */
        test    %r12, %r12
        jle     .Ldone

        mov     24(%rsp), %rsi          /* nl  (inner length)        */
        mov     8(%rsp),  %rdx          /* nj  (k count)             */
        mov     64(%rsp), %r13          /* D   row pointer           */
        mov     32(%rsp), %r14          /* tmp row pointer           */
        mov     %rsi, %rdi
        shl     $3, %rdi                /* nl*8 : D/C row stride     */
        mov     %rdx, %rcx
        shl     $3, %rcx                /* nj*8 : tmp row stride     */

.Lp2_i:
        /* ---- D[i][*] *= beta ---- */
        mov     %r13, %rax
        mov     %rsi, %r9
        sub     $4, %r9
        jb      .Lp2b_tail
.Lp2b_loop:
        vmulpd  (%rax), %ymm14, %ymm0
        vmovupd %ymm0, (%rax)
        add     $32, %rax
        sub     $4, %r9
        jae     .Lp2b_loop
.Lp2b_tail:
        add     $4, %r9
        jz      .Lp2b_done
.Lp2b_s:
        vmulsd  (%rax), %xmm14, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %rax
        dec     %r9
        jnz     .Lp2b_s
.Lp2b_done:

        /* ---- k loop over nj ---- */
        mov     %rdx, %r11              /* k counter = nj            */
        mov     56(%rsp), %rbp          /* C row pointer = C         */
        mov     %r14, %r8               /* &tmp[i][0]                */
.Lp2_k:
        vbroadcastsd (%r8), %ymm1       /* s = tmp[i][k]             */

        mov     %r13, %rax              /* &D[i][0]                  */
        mov     %rbp, %r15              /* &C[k][0]                  */
        mov     %rsi, %r9               /* j counter = nl            */

        sub     $8, %r9
        jb      .Lp2j_4
.Lp2j_8:
        vmovupd (%r15), %ymm2
        vmovupd 32(%r15), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rax), %ymm2, %ymm2
        vaddpd  32(%rax), %ymm3, %ymm3
        vmovupd %ymm2, (%rax)
        vmovupd %ymm3, 32(%rax)
        add     $64, %r15
        add     $64, %rax
        sub     $8, %r9
        jae     .Lp2j_8
.Lp2j_4:
        add     $8, %r9
        cmp     $4, %r9
        jb      .Lp2j_1
        vmovupd (%r15), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rax), %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        add     $32, %r15
        add     $32, %rax
        sub     $4, %r9
.Lp2j_1:
        test    %r9, %r9
        jz      .Lp2j_done
.Lp2j_s:
        vmovsd  (%r15), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rax), %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)
        add     $8, %r15
        add     $8, %rax
        dec     %r9
        jnz     .Lp2j_s
.Lp2j_done:
        add     $8, %r8                 /* next tmp element in row i */
        add     %rdi, %rbp              /* next row of C             */
        dec     %r11
        jnz     .Lp2_k

        add     %rdi, %r13              /* D   += nl*8               */
        add     %rcx, %r14              /* tmp += nj*8               */
        dec     %r12
        jnz     .Lp2_i

.Ldone:
        vzeroupper
        add     $80, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
