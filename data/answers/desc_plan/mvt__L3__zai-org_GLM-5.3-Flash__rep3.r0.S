/*
 * void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * Pass 1 (i-loop, dot products): x1[i] += sum_j A[i*n+j] * y_1[j]
 * Pass 2 (j-loop, column updates, vectorized over contiguous i):
 *                                 x2[i] += sum_j A[j*n+i] * y_2[j]
 *
 * System V AMD64 args: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 */
        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* callee-saved copies of arguments */
        mov     %rdi, %rbx              /* rbx = n                    */
        mov     %r9,  %rbp              /* rbp = A                    */
        mov     %rcx, %r14              /* r14 = y_1 base             */
        mov     %r8,  %r15              /* r15 = y_2 (running ptr)    */
                                        /* x1 stays in %rsi, x2 in %rdx (no calls occur) */

/* ================= PASS 1: x1[i] += dot(row i of A, y_1) ================ */
        mov     %rbp, %r8               /* r8 = running A row base    */
        mov     %rsi, %r9               /* r9 = running x1 pointer    */
        mov     %rbx, %r12              /* outer counter (i)          */
.Lp1_outer:
        mov     %r14, %rcx              /* rcx = y_1 inner pointer    */
        vxorpd  %ymm0, %ymm0, %ymm0    /* dot accumulator = 0        */
        mov     %rbx, %r11
        shr     $2, %r11                /* r11 = n/4 vector chunks    */
        test    %r11, %r11
        jz      .Lp1_reduce
.Lp1_vec:
        vmovupd (%r8),  %ymm1          /* A[i*n+j .. j+3]            */
        vmovupd (%rcx), %ymm2          /* y_1[j .. j+3]              */
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $32, %r8
        add     $32, %rcx
        dec     %r11
        jnz     .Lp1_vec
.Lp1_reduce:
        /* horizontal sum ymm0 -> scalar in xmm0 lane 0
           (safe even when no chunk ran: ymm0 was zeroed) */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0    /* lane0 = total              */
        /* scalar tail over remaining n & 3 elements */
        mov     %rbx, %r10
        and     $3, %r10
        test    %r10, %r10
        jz      .Lp1_store
.Lp1_tail:
        vmovsd  (%r8),  %xmm1          /* A[i*n+j]                   */
        vmulsd  (%rcx), %xmm1, %xmm1   /* * y_1[j]                   */
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $8, %r8
        add     $8, %rcx
        dec     %r10
        jnz     .Lp1_tail
.Lp1_store:
        vaddsd  (%r9), %xmm0, %xmm0    /* += initial x1[i]           */
        vmovsd  %xmm0, (%r9)
        add     $8, %r9
        /* r8 has advanced exactly 8*n bytes: already at next row base */
        dec     %r12
        jnz     .Lp1_outer

/* ================= PASS 2: x2[i] += A[j*n+i] * y_2[j] =================== */
        mov     %rbp, %r8               /* r8 = running A row base (row j) */
        mov     %rbx, %r13              /* outer counter (j)               */
.Lp2_outer:
        vbroadcastsd (%r15), %ymm3     /* ymm3 = y_2[j] in all lanes      */
        vmovsd  (%r15), %xmm2          /* scalar copy for tail            */
        add     $8, %r15
        mov     %rdx, %rcx              /* rcx = running x2 pointer        */
        mov     %rbx, %r11
        shr     $2, %r11
        test    %r11, %r11
        jz      .Lp2_tailpre
.Lp2_vec:
        vmovupd (%rcx), %ymm1          /* x2[i .. i+3]                    */
        vmovupd (%r8),  %ymm4          /* A[j*n+i .. i+3]                 */
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)
        add     $32, %r8
        add     $32, %rcx
        dec     %r11
        jnz     .Lp2_vec
.Lp2_tailpre:
        /* scalar tail over remaining n & 3 elements */
        mov     %rbx, %r10
        and     $3, %r10
        test    %r10, %r10
        jz      .Lp2_next
.Lp2_tail:
        vmovsd  (%r8),  %xmm1          /* A[j*n+i]                        */
        vmulsd  %xmm2, %xmm1, %xmm1    /* * y_2[j]                        */
        vaddsd  (%rcx), %xmm1, %xmm1   /* + x2[i]                         */
        vmovsd  %xmm1, (%rcx)
        add     $8, %r8
        add     $8, %rcx
        dec     %r10
        jnz     .Lp2_tail
.Lp2_next:
        /* r8 has advanced exactly 8*n bytes: already at next row base */
        dec     %r13
        jnz     .Lp2_outer

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mvt, .-mvt
