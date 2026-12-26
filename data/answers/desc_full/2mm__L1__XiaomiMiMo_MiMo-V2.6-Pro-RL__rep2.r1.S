/*
 * void mm2(long ni, long nj, long nk, long nl,
 *         double alpha, double beta,
 *         double *tmp, const double *A, const double *B,
 *         const double *C, double *D);
 *
 *   tmp = alpha * (A * B)   (ni x nk) * (nk x nj) -> (ni x nj)
 *   D   = beta * D + tmp*C  (ni x nj) * (nj x nl) -> (ni x nl)
 *
 * Row-major, sizes >= 1, no overlap. tmp is scratch (its contents after
 * the call are not checked), but must hold correct values while used.
 *
 * SysV AMD64 ABI at entry:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8   = tmp, r9 = A
 *   8(%rsp)  = B, 16(%rsp) = C, 24(%rsp) = D
 *
 * No calls; SSE2/AVX/AVX2 only.
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 6 pushes -> 48 bytes: B = 56(%rsp), C = 64(%rsp), D = 72(%rsp) */

        movq    %rdi, %r15              /* r15 = ni                        */
        leaq    (,%rsi,8), %r14         /* r14 = nj*8  (row stride of B,tmp)*/
        movq    %rdx, %r13              /* r13 = nk                        */
        leaq    (,%rcx,8), %r12         /* r12 = nl*8  (row stride of C,D) */
        movq    %r8, %rbx               /* rbx = tmp (base)                */
        movq    %r9, %rsi               /* rsi = A row pointer             */
        movq    56(%rsp), %rbp          /* rbp = B (base)                  */

        vbroadcastsd %xmm0, %ymm13      /* ymm13 = alpha (all lanes)       */
        vbroadcastsd %xmm1, %ymm12      /* ymm12 = beta  (all lanes)       */

        /* ==================================================================
           Phase 1:  tmp = alpha * (A * B)

           for each row i:
             for each block of 8 columns j:
                 acc = 0
                 for k = 0..nk-1:
                     acc[0..3] += A[i][k] * B[k][j..j+3]
                     acc[4..7] += A[i][k] * B[k][j+4..j+7]
                 tmp[i][j..j+7] = alpha * acc

           Cumulative order over k is the natural order, matching the naïve
           loop bit for bit.  Remainder columns (nj mod 8) are computed with
           vmaskmovpd, which never touches memory outside the active lanes.
           ================================================================== */
        movq    %rbx, %r9               /* r9 = tmp row pointer            */
        xorl    %edi, %edi              /* rdi = i                          */
        cmpq    %r15, %rdi
        jge     .Lph2

.Li1:
        xorl    %r10d, %r10d            /* r10 = byte offset in the row      */
.Lj1:
        movq    %r14, %rax
        subq    %r10, %rax              /* remaining bytes in the row        */
        jz      .Lnxt1                  /* row complete                      */
        cmpq    $64, %rax
        jb      .Ltail1                 /* < 8 columns left                  */

        /* -------- 8 columns: two ymm accumulators -------- */
        leaq    (%rbp,%r10), %rdx       /* rdx = &B[k][j]                    */
        xorl    %ecx, %ecx              /* ecx = k                           */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
.Lk1:
        cmpq    %r13, %rcx
        jge     .Lk1d
        vbroadcastsd (%rsi,%rcx,8), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r14, %rdx
        incq    %rcx
        jmp     .Lk1
.Lk1d:
        vmulpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm1, %ymm1
        vmovupd %ymm0, (%r9,%r10)
        vmovupd %ymm1, 32(%r9,%r10)
        addq    $64, %r10
        jmp     .Lj1

        /* -------- tail: 1..7 remaining columns -------- */
.Ltail1:
        movq    %rax, %r8
        shrq    $3, %r8                 /* r8 = rem = 1..7                */
        xorl    %r11d, %r11d            /* idx2 = 0                        */
        cmpq    $4, %r8
        jbe     .Lm1
        leaq    -4(%r8), %r11           /* idx2 = rem - 4 (if rem > 4)     */
.Lm1:
        movq    %r8, %rax               /* idx1 = min(rem, 4)              */
        cmpq    $4, %rax
        jbe     .Lm2
        movl    $4, %eax
.Lm2:
        shlq    $5, %rax
        shlq    $5, %r11
        leaq    mask_tab(%rip), %r8
        vmovupd (%r8,%rax), %ymm5       /* mask for the first vector       */
        vmovupd (%r8,%r11), %ymm6       /* mask for the second vector      */

        leaq    (%rbp,%r10), %rdx
        xorl    %ecx, %ecx
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
.Lk1t:
        cmpq    %r13, %rcx
        jge     .Lk1td
        vbroadcastsd (%rsi,%rcx,8), %ymm2
        vmaskmovpd (%rdx), %ymm5, %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmaskmovpd 32(%rdx), %ymm6, %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r14, %rdx
        incq    %rcx
        jmp     .Lk1t
.Lk1td:
        vmulpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm1, %ymm1
        vmaskmovpd %ymm0, %ymm5, (%r9,%r10)
        vmaskmovpd %ymm1, %ymm6, 32(%r9,%r10)

.Lnxt1:
        addq    %r14, %r9                       /* next row of tmp          */
        leaq    (,%r13,8), %rax
        addq    %rax, %rsi                      /* next row of A           */
        incq    %rdi
        cmpq    %r15, %rdi
        jl      .Li1

.Lph2:
        /* ==================================================================
           Phase 2:  D = beta * D + tmp * C

           D[i][j..j+7] = beta * D[i][j..j+7]
                          + sum_{k=0..nj-1} tmp[i][k]*C[k][j..j+7]

           Tail columns again use vmaskmovpd, which never touches memory
           outside the masked-in lanes.
           ================================================================== */
        movq    %r14, %r13
        shrq    $3, %r13                /* r13 = nj (k count in phase 2)     */
        movq    64(%rsp), %rbp          /* rbp = C (base)                    */
        movq    72(%rsp), %rsi          /* rsi = D row pointer               */
        movq    %rbx, %r9               /* r9  = tmp row pointer             */
        xorl    %edi, %edi              /* rdi = i                           */
        cmpq    %r15, %rdi
        jge     .Ldone

.Li2:
        xorl    %r10d, %r10d
.Lj2:
        movq    %r12, %rax
        subq    %r10, %rax
        jz      .Lnxt2
        cmpq    $64, %rax
        jb      .Ltail2

        leaq    (%rbp,%r10), %rdx
        xorl    %ecx, %ecx
        vmovupd (%rsi,%r10), %ymm0
        vmulpd  %ymm12, %ymm0, %ymm0    /* beta * D[i][j..j+3]               */
        vmovupd 32(%rsi,%r10), %ymm1
        vmulpd  %ymm12, %ymm1, %ymm1    /* beta * D[i][j+4..j+7]             */
.Lk2:
        cmpq    %r13, %rcx
        jge     .Lk2d
        vbroadcastsd (%r9,%rcx,8), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r12, %rdx
        incq    %rcx
        jmp     .Lk2
.Lk2d:
        vmovupd %ymm0, (%rsi,%r10)
        vmovupd %ymm1, 32(%rsi,%r10)
        addq    $64, %r10
        jmp     .Lj2

.Ltail2:
        movq    %rax, %r8
        shrq    $3, %r8                 /* rem = 1..7                        */
        xorl    %r11d, %r11d
        cmpq    $4, %r8
        jbe     .Lm3
        leaq    -4(%r8), %r11
.Lm3:
        movq    %r8, %rax
        cmpq    $4, %rax
        jbe     .Lm4
        movl    $4, %eax
.Lm4:
        shlq    $5, %rax
        shlq    $5, %r11
        leaq    mask_tab(%rip), %r8
        vmovupd (%r8,%rax), %ymm5
        vmovupd (%r8,%r11), %ymm6

        vmaskmovpd (%rsi,%r10), %ymm5, %ymm0
        vmulpd  %ymm12, %ymm0, %ymm0
        vmaskmovpd 32(%rsi,%r10), %ymm6, %ymm1
        vmulpd  %ymm12, %ymm1, %ymm1

        leaq    (%rbp,%r10), %rdx
        xorl    %ecx, %ecx
.Lk2t:
        cmpq    %r13, %rcx
        jge     .Lk2td
        vbroadcastsd (%r9,%rcx,8), %ymm2
        vmaskmovpd (%rdx), %ymm5, %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmaskmovpd 32(%rdx), %ymm6, %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r12, %rdx
        incq    %rcx
        jmp     .Lk2t
.Lk2td:
        vmaskmovpd %ymm0, %ymm5, (%rsi,%r10)
        vmaskmovpd %ymm1, %ymm6, 32(%rsi,%r10)

.Lnxt2:
        addq    %r12, %rsi
        addq    %r14, %r9
        incq    %rdi
        cmpq    %r15, %rdi
        jl      .Li2

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .section .rodata
        .align  32
/* mask_tab[i] has vmaskmovpd bits for i active lanes (i = 0..4). */
mask_tab:
        .quad   0, 0, 0, 0
        .quad   -1, 0, 0, 0
        .quad   -1, -1, 0, 0
        .quad   -1, -1, -1, 0
        .quad   -1, -1, -1, -1

        .section .note.GNU-stack,"",@progbits
