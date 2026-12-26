/* gemver: x86-64 AVX/AVX2 implementation (no FMA, no AVX-512)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Arguments:
 *   rdi = n
 *   xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   stack: w, x, y, z
 */

        .text
        .globl  gemver
        .type   gemver,@function
gemver:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     56(%rsp), %r12          /* w */
        mov     64(%rsp), %r13          /* x */
        mov     72(%rsp), %r14          /* y */
        mov     80(%rsp), %r15          /* z */

        vbroadcastsd %xmm0, %ymm14      /* alpha */
        vbroadcastsd %xmm1, %ymm15      /* beta  */

        mov     %rdi, %rbp
        shl     $3, %rbp                /* row stride in bytes = 8*n */

        test    %rdi, %rdi
        jle     .Lret

/* ------------------------------------------------------------------ */
/* Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                      */
/* ------------------------------------------------------------------ */
        xor     %rax, %rax              /* i */
        mov     %rsi, %r10              /* &A[i][0] */
.L1_row:
        cmp     %rdi, %rax
        jge     .L1_done

        vbroadcastsd (%rdx,%rax,8), %ymm0       /* u1[i] */
        vbroadcastsd (%r8,%rax,8), %ymm1        /* u2[i] */

        xor     %rbx, %rbx                      /* j */
        mov     %rdi, %r11
        and     $-4, %r11
.L1_j4:
        cmp     %r11, %rbx
        jge     .L1_jrem
        vmovupd (%rcx,%rbx,8), %ymm2            /* v1[j..j+3] */
        vmovupd (%r9,%rbx,8), %ymm3             /* v2[j..j+3] */
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r10,%rbx,8), %ymm4
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r10,%rbx,8)
        add     $4, %rbx
        jmp     .L1_j4
.L1_jrem:
        cmp     %rdi, %rbx
        jge     .L1_next
        vmovsd  (%rcx,%rbx,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r9,%rbx,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%r10,%rbx,8), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%rbx,8)
        inc     %rbx
        jmp     .L1_jrem
.L1_next:
        add     %rbp, %r10
        inc     %rax
        jmp     .L1_row
.L1_done:

/* ------------------------------------------------------------------ */
/* Phase 2: x[i] += beta * sum_j A[j][i]*y[j]                         */
/* processed in blocks of 8 / 4 / 1 columns                           */
/* ------------------------------------------------------------------ */
        xor     %rax, %rax              /* column index ib */
        mov     %rdi, %r11
        and     $-8, %r11
.L2_blk8:
        cmp     %r11, %rax
        jge     .L2_blk4
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        lea     (%rsi,%rax,8), %r10     /* &A[0][ib] */
        xor     %rbx, %rbx              /* j */
.L2_j8:
        cmp     %rdi, %rbx
        jge     .L2_fin8
        vbroadcastsd (%r14,%rbx,8), %ymm0       /* y[j] */
        vmovupd (%r10), %ymm4
        vmovupd 32(%r10), %ymm5
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        add     %rbp, %r10
        inc     %rbx
        jmp     .L2_j8
.L2_fin8:
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd 32(%r13,%rax,8), %ymm5
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        vmovupd %ymm4, (%r13,%rax,8)
        vmovupd %ymm5, 32(%r13,%rax,8)
        add     $8, %rax
        jmp     .L2_blk8

.L2_blk4:
        mov     %rdi, %r11
        and     $-4, %r11
        cmp     %r11, %rax
        jge     .L2_rem
        vxorpd  %ymm2, %ymm2, %ymm2
        lea     (%rsi,%rax,8), %r10
        xor     %rbx, %rbx
.L2_j4:
        cmp     %rdi, %rbx
        jge     .L2_fin4
        vbroadcastsd (%r14,%rbx,8), %ymm0
        vmovupd (%r10), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        add     %rbp, %r10
        inc     %rbx
        jmp     .L2_j4
.L2_fin4:
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd (%r13,%rax,8), %ymm4
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        add     $4, %rax

.L2_rem:
        cmp     %rdi, %rax
        jge     .L2_done
        vxorpd  %xmm2, %xmm2, %xmm2
        lea     (%rsi,%rax,8), %r10
        xor     %rbx, %rbx
.L2_j1:
        cmp     %rdi, %rbx
        jge     .L2_fin1
        vmovsd  (%r10), %xmm4
        vmulsd  (%r14,%rbx,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        add     %rbp, %r10
        inc     %rbx
        jmp     .L2_j1
.L2_fin1:
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  (%r13,%rax,8), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        inc     %rax
        jmp     .L2_rem
.L2_done:

/* ------------------------------------------------------------------ */
/* Phase 3: x[i] += z[i]                                              */
/* ------------------------------------------------------------------ */
        xor     %rax, %rax
        mov     %rdi, %r11
        and     $-4, %r11
.L3_4:
        cmp     %r11, %rax
        jge     .L3_rem
        vmovupd (%r13,%rax,8), %ymm0
        vaddpd  (%r15,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax,8)
        add     $4, %rax
        jmp     .L3_4
.L3_rem:
        cmp     %rdi, %rax
        jge     .L3_done
        vmovsd  (%r13,%rax,8), %xmm0
        vaddsd  (%r15,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        inc     %rax
        jmp     .L3_rem
.L3_done:

/* ------------------------------------------------------------------ */
/* Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]                        */
/* ------------------------------------------------------------------ */
        xor     %rax, %rax              /* i */
        mov     %rsi, %r10              /* &A[i][0] */
.L4_row:
        cmp     %rdi, %rax
        jge     .L4_done
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xor     %rbx, %rbx              /* j */
        mov     %rdi, %r11
        and     $-8, %r11
.L4_j8:
        cmp     %r11, %rbx
        jge     .L4_j4
        vmovupd (%r10,%rbx,8), %ymm4
        vmovupd 32(%r10,%rbx,8), %ymm5
        vmulpd  (%r13,%rbx,8), %ymm4, %ymm4
        vmulpd  32(%r13,%rbx,8), %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        add     $8, %rbx
        jmp     .L4_j8
.L4_j4:
        vaddpd  %ymm3, %ymm2, %ymm2
        mov     %rdi, %r11
        and     $-4, %r11
        cmp     %r11, %rbx
        jge     .L4_hsum
        vmovupd (%r10,%rbx,8), %ymm4
        vmulpd  (%r13,%rbx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        add     $4, %rbx
.L4_hsum:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        cmp     %rdi, %rbx
        jge     .L4_fin
.L4_j1:
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  (%r13,%rbx,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        inc     %rbx
        cmp     %rdi, %rbx
        jl      .L4_j1
.L4_fin:
        vmulsd  %xmm14, %xmm2, %xmm2
        vmovsd  (%r12,%rax,8), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r12,%rax,8)
        add     %rbp, %r10
        inc     %rax
        jmp     .L4_row
.L4_done:

.Lret:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
