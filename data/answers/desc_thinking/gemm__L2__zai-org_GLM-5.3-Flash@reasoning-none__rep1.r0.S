# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V x86-64: rdi=ni rsi=nj rdx=nk xmm0=alpha xmm1=beta rcx=C r8=A r9=B
#
# C = alpha*A*B + beta*C ; A: ni x nk, B: nk x nj, C: ni x nj (row-major)
#
# Per output row i we form T = A[i,:]*B (columns blocked into 16-, 4- and
# 1-wide units, k accumulated in vector registers) and then write
# C[i,j] = alpha*T[j] + beta*C[i,j].  All vector code is plain AVX
# (VEX-encoded FP); no FMA, no AVX-512, no calls, all sizes runtime values.

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $24, %rsp                /* keep rsp 16-byte aligned */

        /* grab scalar arguments */
        mov     %rsi, %r13               /* r13 = nj                        */
        mov     %rdx, %r14               /* r14 = nk                        */
        mov     %rcx, %rbx               /* rbx = current row of C          */
        mov     %r8,  %rbp               /* rbp = current row of A          */
        mov     %r9,  %r12               /* r12 = B                         */

        /* loop limits derived from the runtime sizes */
        mov     %r13, %rax
        and     $-4,  %rax               /* rax = S4  = nj - (nj mod 4)     */
        and     $-16, %rsi               /* rsi = S16 = nj - (nj mod 16)    */

        /* replicate alpha / beta across full ymm registers */
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm0       /* ymm0 = alpha (4x)               */
        vbroadcastsd 8(%rsp), %ymm1      /* ymm1 = beta  (4x)               */

        test    %rdi, %rdi               /* safety: ni == 0 -> nothing      */
        je      .Ldone

.Lrow:                                   /* process row i; rdi counts rows  */
        xor     %ecx, %ecx               /* rcx = j (in doubles)            */
        cmp     %rsi, %rcx
        jae     .Lfchk

/* ---- blocks of 16 columns, 4 ymm accumulators ---- */
.Lb16:
        vxorpd  %ymm4, %ymm4, %ymm4      /* T[j+0..3]   = 0 */
        vxorpd  %ymm5, %ymm5, %ymm5      /* T[j+4..7]   = 0 */
        vxorpd  %ymm6, %ymm6, %ymm6      /* T[j+8..11]  = 0 */
        vxorpd  %ymm7, %ymm7, %ymm7      /* T[j+12..15] = 0 */
        mov     %r12, %r15               /* r15 = &B[k][0] for current k    */
        xor     %edx, %edx               /* rdx = k                         */
        .p2align 4
.Lk16:
        vbroadcastsd (%rbp,%rdx,8), %ymm3     /* ymm3 = A[i][k]             */
        vmulpd  (%r15,%rcx,8), %ymm3, %ymm8   /* a * B[k][j..j+3]           */
        vaddpd  %ymm8, %ymm4, %ymm4
        vmulpd  32(%r15,%rcx,8), %ymm3, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5
        vmulpd  64(%r15,%rcx,8), %ymm3, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  96(%r15,%rcx,8), %ymm3, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        lea     (%r15,%r13,8), %r15      /* next row of B                   */
        inc     %rdx
        cmp     %r14, %rdx
        jb      .Lk16

        /* C[j..j+15] = alpha*T + beta*C */
        vmulpd  %ymm4, %ymm0, %ymm8
        vmulpd  %ymm5, %ymm0, %ymm9
        vmulpd  %ymm6, %ymm0, %ymm10
        vmulpd  %ymm7, %ymm0, %ymm11
        vmovupd (%rbx,%rcx,8), %ymm12
        vmovupd 32(%rbx,%rcx,8), %ymm13
        vmovupd 64(%rbx,%rcx,8), %ymm14
        vmovupd 96(%rbx,%rcx,8), %ymm15
        vmulpd  %ymm12, %ymm1, %ymm12
        vmulpd  %ymm13, %ymm1, %ymm13
        vmulpd  %ymm14, %ymm1, %ymm14
        vmulpd  %ymm15, %ymm1, %ymm15
        vaddpd  %ymm12, %ymm8, %ymm8
        vaddpd  %ymm13, %ymm9, %ymm9
        vaddpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm15, %ymm11, %ymm11
        vmovupd %ymm8,  (%rbx,%rcx,8)
        vmovupd %ymm9,  32(%rbx,%rcx,8)
        vmovupd %ymm10, 64(%rbx,%rcx,8)
        vmovupd %ymm11, 96(%rbx,%rcx,8)

        add     $16, %rcx
        cmp     %rsi, %rcx
        jb      .Lb16

/* ---- blocks of 4 columns ---- */
.Lfchk:
        cmp     %rax, %rcx
        jae     .Ltchk
.Lb4:
        vxorpd  %ymm4, %ymm4, %ymm4
        mov     %r12, %r15
        xor     %edx, %edx
        .p2align 4
.Lk4:
        vbroadcastsd (%rbp,%rdx,8), %ymm3
        vmulpd  (%r15,%rcx,8), %ymm3, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        lea     (%r15,%r13,8), %r15
        inc     %rdx
        cmp     %r14, %rdx
        jb      .Lk4
        vmulpd  %ymm4, %ymm0, %ymm8
        vmovupd (%rbx,%rcx,8), %ymm9
        vmulpd  %ymm9, %ymm1, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm8
        vmovupd %ymm8, (%rbx,%rcx,8)
        add     $4, %rcx
        cmp     %rax, %rcx
        jb      .Lb4

/* ---- remaining columns (up to 3), one at a time ---- */
.Ltchk:
        cmp     %r13, %rcx
        jae     .Lrowend
.Ltj:
        vxorpd  %xmm3, %xmm3, %xmm3      /* sum = 0.0                       */
        mov     %r12, %r15
        xor     %edx, %edx
        .p2align 4
.Ltk:
        vmovsd  (%rbp,%rdx,8), %xmm4     /* A[i][k]                         */
        vmulsd  (%r15,%rcx,8), %xmm4, %xmm4   /* * B[k][j]                  */
        vaddsd  %xmm4, %xmm3, %xmm3
        lea     (%r15,%r13,8), %r15
        inc     %rdx
        cmp     %r14, %rdx
        jb      .Ltk
        vmulsd  %xmm0, %xmm3, %xmm3      /* sum *= alpha                    */
        vmovsd  (%rbx,%rcx,8), %xmm4     /* C[i][j]                         */
        vmulsd  %xmm1, %xmm4, %xmm4      /* *= beta                         */
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rbx,%rcx,8)
        inc     %rcx
        cmp     %r13, %rcx
        jb      .Ltj

.Lrowend:
        lea     (%rbx,%r13,8), %rbx      /* -> next row of C                */
        lea     (%rbp,%r14,8), %rbp      /* -> next row of A                */
        dec     %rdi
        jne     .Lrow

.Ldone:
        vzeroupper
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
