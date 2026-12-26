/* cholesky.S  --  long cholesky(long n, double *A)
 *
 * In-place left-looking Cholesky (lower triangular factor stored in the
 * lower part of the row-major n x n matrix A).  Returns 0 on success,
 * or j+1 for the first column j whose pivot is not > 0.
 *
 * SysV x86-64, AVX/AVX2 (no AVX-512, no FMA required, no external calls).
 */

        .text

/* ---------------------------------------------------------------- */
/* horizontal sum of a ymm register of 4 doubles -> low lane scalar */
/* clobbers %xmm3                                                   */
/* ---------------------------------------------------------------- */
        .macro HSUM ylo, xlo
        vextractf128    $1, \ylo, %xmm3
        vaddpd          %xmm3, \xlo, \xlo
        vunpckhpd       \xlo, \xlo, %xmm3
        vaddsd          %xmm3, \xlo, \xlo
        .endm

/* ---------------------------------------------------------------- */
/* DOT1 p1, p2, cnt :  %xmm0 = sum_{k<cnt} p1[k]*p2[k]              */
/* clobbers %ymm0-%ymm3, %rcx, %rdx                                 */
/* ---------------------------------------------------------------- */
        .macro DOT1 p1, p2, cnt
        vxorpd          %ymm0, %ymm0, %ymm0
        vxorpd          %ymm1, %ymm1, %ymm1
        xor             %rcx, %rcx
        mov             \cnt, %rdx
        and             $-8, %rdx
        jz              3f
1:      vmovupd         (\p1,%rcx,8), %ymm2
        vmovupd         32(\p1,%rcx,8), %ymm3
        vmulpd          (\p2,%rcx,8), %ymm2, %ymm2
        vmulpd          32(\p2,%rcx,8), %ymm3, %ymm3
        vaddpd          %ymm2, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm1, %ymm1
        add             $8, %rcx
        cmp             %rdx, %rcx
        jb              1b
3:      vaddpd          %ymm1, %ymm0, %ymm0
        HSUM            %ymm0, %xmm0
        cmp             \cnt, %rcx
        jae             5f
4:      vmovsd          (\p1,%rcx,8), %xmm1
        vmulsd          (\p2,%rcx,8), %xmm1, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0
        inc             %rcx
        cmp             \cnt, %rcx
        jb              4b
5:
        .endm

/* ---------------------------------------------------------------- */
        .globl  cholesky
        .type   cholesky, @function
        .p2align 4
cholesky:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        /* rdi = n, rsi = A */
        mov     %rdi, %r10
        shl     $3, %r10                /* r10 = n*8  (row stride, bytes) */
        mov     %rsi, %r9               /* r9 = &A[j*n], j = 0            */
        xor     %r8, %r8                /* r8 = j                         */

        .p2align 4
.Ljloop:
        cmp     %rdi, %r8
        jge     .Ldone

        /* ---- pivot: d = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
        DOT1    %r9, %r9, %r8
        vmovsd  (%r9,%r8,8), %xmm3
        vsubsd  %xmm0, %xmm3, %xmm3
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm3            /* compare d with 0.0 */
        jbe     .Lfail                  /* !(d > 0.0) or NaN  */
        vsqrtsd %xmm3, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r8,8)
        vmovapd %xmm3, %xmm15           /* keep d */

        /* ---- update sub-diagonal entries of column j ---- */
        lea     1(%r8), %r11            /* i = j+1          */
        lea     (%r9,%r10), %r12        /* &A[i*n]          */

        .p2align 4
.Li4:
        lea     4(%r11), %rax
        cmp     %rdi, %rax
        jg      .Lirem                  /* fewer than 4 rows left */

        lea     (%r12,%r10), %rbx
        lea     (%rbx,%r10), %r13
        lea     (%r13,%r10), %r14

        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        xor     %rcx, %rcx
        mov     %r8, %rdx
        and     $-4, %rdx
        jz      3f
        .p2align 4
1:      vmovupd (%r9,%rcx,8), %ymm0             /* row j chunk */
        vmovupd (%r12,%rcx,8), %ymm1
        vmovupd (%rbx,%rcx,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd (%r13,%rcx,8), %ymm1
        vmovupd (%r14,%rcx,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm6, %ymm6
        vaddpd  %ymm2, %ymm7, %ymm7
        add     $4, %rcx
        cmp     %rdx, %rcx
        jb      1b
3:
        HSUM    %ymm4, %xmm4
        HSUM    %ymm5, %xmm5
        HSUM    %ymm6, %xmm6
        HSUM    %ymm7, %xmm7

        cmp     %r8, %rcx
        jae     5f
4:      vmovsd  (%r9,%rcx,8), %xmm0
        vmovsd  (%r12,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        vmovsd  (%rbx,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm5, %xmm5
        vmovsd  (%r13,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm6, %xmm6
        vmovsd  (%r14,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7
        inc     %rcx
        cmp     %r8, %rcx
        jb      4b
5:
        vmovsd  (%r12,%r8,8), %xmm0
        vsubsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%r8,8)

        vmovsd  (%rbx,%r8,8), %xmm0
        vsubsd  %xmm5, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%r8,8)

        vmovsd  (%r13,%r8,8), %xmm0
        vsubsd  %xmm6, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%r8,8)

        vmovsd  (%r14,%r8,8), %xmm0
        vsubsd  %xmm7, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%r8,8)

        add     $4, %r11
        lea     (%r12,%r10,4), %r12
        jmp     .Li4

        .p2align 4
.Lirem:
        cmp     %rdi, %r11
        jge     .Ljnext
        DOT1    %r9, %r12, %r8
        vmovsd  (%r12,%r8,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vdivsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%r8,8)
        add     %r10, %r12
        inc     %r11
        jmp     .Lirem

.Ljnext:
        inc     %r8
        add     %r10, %r9
        jmp     .Ljloop

.Ldone:
        xor     %eax, %eax
        jmp     .Lret
.Lfail:
        lea     1(%r8), %rax
.Lret:
        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
