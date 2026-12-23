/* cholesky: long cholesky(long n, double *A)
 *
 * Left-looking Cholesky factorization (lower triangular, in place).
 * Returns 0 on success, j+1 if the j-th pivot is not > 0.
 *
 * x86-64 System V, AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 *
 * rdi = n, rsi = A  ->  rax = result
 */

        .section .rodata
        .align  32
/* lane masks for the k-remainder (rem = j & 3), 32 bytes per entry */
.Lmaskt:
        .quad   0, 0, 0, 0                      /* rem = 0 (unused)   */
        .quad   -1, 0, 0, 0                     /* rem = 1            */
        .quad   -1, -1, 0, 0                    /* rem = 2            */
        .quad   -1, -1, -1, 0                   /* rem = 3            */

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r9               /* n                              */
        mov     %rdi, %r11
        shl     $3, %r11                /* stride = n*8 bytes             */
        mov     %rsi, %rbx              /* rbx = &A[j][0], j = 0          */
        mov     %r9, %rax
        imul    %r11, %rax
        add     %rsi, %rax
        mov     %rax, %rdi              /* rdi = A + n*stride (row end)   */
        leaq    .Lmaskt(%rip), %rsi     /* rsi = mask table               */
        xor     %r8d, %r8d              /* j = 0                          */

/* ===================== loop over columns j ===================== */
.Ljloop:
        cmp     %r9, %r8
        jge     .Ldone

/* ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %eax, %eax
        mov     %r8, %rdx
        and     $-4, %rdx               /* vectorized part length         */
        je      .Ldiag_tail
.Ldiag_v:
        vmovupd (%rbx,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $4, %rax
        cmp     %rdx, %rax
        jb      .Ldiag_v
.Ldiag_tail:
        mov     %r8, %rcx
        and     $3, %rcx
        je      .Ldiag_red
        shl     $5, %rcx
        vmovupd (%rsi,%rcx), %ymm8
        vmaskmovpd (%rbx,%rax,8), %ymm8, %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
.Ldiag_red:
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%rbx,%r8,8), %xmm3
        vsubsd  %xmm0, %xmm3, %xmm3     /* d                              */
        vxorpd  %xmm4, %xmm4, %xmm4
        vucomisd %xmm4, %xmm3           /* d ? 0.0                        */
        jbe     .Lfail                  /* !(d > 0.0)  (also NaN)         */
        vsqrtsd %xmm3, %xmm3, %xmm13    /* xmm13 = d = sqrt(d)            */
        vmovsd  %xmm13, (%rbx,%r8,8)
        vbroadcastsd %xmm13, %ymm14     /* ymm14 = [d,d,d,d]              */

        lea     (%rbx,%r11), %r12       /* row pointer for i = j+1        */

/* ---- four rows i at a time ---- */
.Li4_chk:
        lea     (%r12,%r11,4), %rax
        cmp     %rdi, %rax
        ja      .Li1_chk                /* fewer than 4 rows remaining    */

        lea     (%r12,%r11), %r13
        lea     (%r13,%r11), %r14
        lea     (%r14,%r11), %r15
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xor     %eax, %eax
        mov     %r8, %rdx
        and     $-4, %rdx
        je      .Lk4_tail
.Lk4_loop:
        vmovupd (%rbx,%rax,8), %ymm15           /* row j block            */
        vmulpd  (%r12,%rax,8), %ymm15, %ymm4
        vmulpd  (%r13,%rax,8), %ymm15, %ymm5
        vmulpd  (%r14,%rax,8), %ymm15, %ymm6
        vmulpd  (%r15,%rax,8), %ymm15, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        add     $4, %rax
        cmp     %rdx, %rax
        jb      .Lk4_loop
.Lk4_tail:
        mov     %r8, %rcx
        and     $3, %rcx
        je      .Lk4_red
        shl     $5, %rcx
        vmovupd (%rsi,%rcx), %ymm8
        vmaskmovpd (%rbx,%rax,8), %ymm8, %ymm15
        vmaskmovpd (%r12,%rax,8), %ymm8, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmaskmovpd (%r13,%rax,8), %ymm8, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmaskmovpd (%r14,%rax,8), %ymm8, %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmaskmovpd (%r15,%rax,8), %ymm8, %ymm7
        vmulpd  %ymm15, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
.Lk4_red:
        /* reduce the four accumulators to [s0,s1,s2,s3] in ymm4 */
        vhaddpd %ymm1, %ymm0, %ymm4             /* a01 b01 a23 b23        */
        vhaddpd %ymm3, %ymm2, %ymm5             /* c01 d01 c23 d23        */
        vextractf128 $1, %ymm4, %xmm6
        vaddpd  %xmm6, %xmm4, %xmm4             /* [asum, bsum]           */
        vextractf128 $1, %ymm5, %xmm7
        vaddpd  %xmm7, %xmm5, %xmm5             /* [csum, dsum]           */
        vinsertf128 $1, %xmm5, %ymm4, %ymm4

        /* gather A[i][j] for the four rows */
        vmovsd  (%r12,%r8,8), %xmm6
        vmovhpd (%r13,%r8,8), %xmm6, %xmm6
        vmovsd  (%r14,%r8,8), %xmm7
        vmovhpd (%r15,%r8,8), %xmm7, %xmm7
        vinsertf128 $1, %xmm7, %ymm6, %ymm6

        vsubpd  %ymm4, %ymm6, %ymm6             /* s = A[i][j] - dot      */
        vdivpd  %ymm14, %ymm6, %ymm6            /* s / d                  */

        vextractf128 $1, %ymm6, %xmm7
        vmovsd  %xmm6, (%r12,%r8,8)
        vmovhpd %xmm6, (%r13,%r8,8)
        vmovsd  %xmm7, (%r14,%r8,8)
        vmovhpd %xmm7, (%r15,%r8,8)

        lea     (%r12,%r11,4), %r12
        jmp     .Li4_chk

/* ---- remaining rows, one at a time ---- */
.Li1_chk:
        cmp     %rdi, %r12
        jae     .Lnextj

        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %eax, %eax
        mov     %r8, %rdx
        and     $-4, %rdx
        je      .Lk1_tail
.Lk1_loop:
        vmovupd (%rbx,%rax,8), %ymm15
        vmulpd  (%r12,%rax,8), %ymm15, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $4, %rax
        cmp     %rdx, %rax
        jb      .Lk1_loop
.Lk1_tail:
        mov     %r8, %rcx
        and     $3, %rcx
        je      .Lk1_red
        shl     $5, %rcx
        vmovupd (%rsi,%rcx), %ymm8
        vmaskmovpd (%rbx,%rax,8), %ymm8, %ymm15
        vmaskmovpd (%r12,%rax,8), %ymm8, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
.Lk1_red:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  (%r12,%r8,8), %xmm5
        vsubsd  %xmm0, %xmm5, %xmm5
        vdivsd  %xmm13, %xmm5, %xmm5
        vmovsd  %xmm5, (%r12,%r8,8)
        add     %r11, %r12
        jmp     .Li1_chk

.Lnextj:
        add     %r11, %rbx
        inc     %r8
        jmp     .Ljloop

/* ===================== exits ===================== */
.Ldone:
        xor     %eax, %eax
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

.Lfail:
        lea     1(%r8), %rax
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
