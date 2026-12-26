/*
 * void mm2(long ni, long nj, long nk, long nl,
 *         double alpha, double beta,
 *         double *tmp, const double *A, const double *B,
 *         const double *C, double *D);
 *
 *   tmp = alpha * (A * B)          (ni x nk) * (nk x nj)  ->  (ni x nj)
 *   D   = beta * D + tmp * C       (ni x nj) * (nj x nl)  ->  (ni x nl)
 *
 * All matrices are stored row major; every size is >= 1; no arrays overlap.
 * tmp is scratch space (its final contents do not matter, but it must be
 * correct while it is used).
 *
 * SysV AMD64 ABI, at entry:
 *   rdi = ni,  rsi = nj,  rdx = nk,  rcx = nl
 *   xmm0 = alpha,  xmm1 = beta
 *   r8   = tmp,  r9  = A
 *   8(%rsp)  = B
 *   16(%rsp) = C
 *   24(%rsp) = D
 *
 * No calls are performed; SSE2/AVX/AVX2 only.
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
        /* 6 pushes -> 48 bytes: B is now at 56(%rsp), C at 64(%rsp), D at 72(%rsp) */

        movq    %rdi, %r15              /* r15 = ni                          */
        leaq    (,%rsi,8), %r14         /* r14 = nj*8  (row stride of B,tmp) */
        movq    %rdx, %r13              /* r13 = nk    (A row stride = 8*r13)*/
        leaq    (,%rcx,8), %r12         /* r12 = nl*8  (row stride of C,D)   */
        movq    %r8, %rbx               /* rbx = tmp (base, never changed)   */
        movq    %r9, %rsi               /* rsi = A row pointer (walks down)  */
        movq    56(%rsp), %rbp          /* rbp = B (base)                    */

        vbroadcastsd %xmm0, %ymm13      /* ymm13 = alpha (all lanes)         */
        vbroadcastsd %xmm1, %ymm12      /* ymm12 = beta  (all lanes)         */

        /* ==================================================================
           Phase 1 :  tmp = alpha * (A * B)

           for every i :  for every j block of 8 columns
                              acc = 0 ;  acc += A[i][k]*B[k][j..]  (k = 0..nk-1)
                              tmp[i][j..] = alpha * acc
           Accumulation order over k is identical to the naive scalar loop,
           so the results match bit for bit.  Columns j with (nj-j) mod 8 != 0
           are handled with masked loads/stores (AVX vmaskmovpd).
           ================================================================== */
        movq    %rbx, %r9               /* r9  = tmp row pointer (walks)     */
        xorl    %edi, %edi              /* rdi = i                           */
        cmpq    %r15, %rdi
        jge     .Lph2

.Li1:
        xorl    %r10d, %r10d            /* r10 = byte offset inside the row  */
.Lj1:
        movq    %r14, %rax
        subq    %r10, %rax              /* rax = remaining bytes in the row  */
        jz      .Lnxt1                  /* row finished                      */
        cmpq    $64, %rax
        jb      .Ltail1                 /* 1..7 columns left                 */

        /* -------- 8 columns:  two ymm accumulators -------- */
        leaq    (%rbp,%r10), %rdx       /* rdx = B + j                       */
        xorl    %ecx, %ecx              /* ecx = k                           */
        vpxor   %ymm0, %ymm0, %ymm0     /* acc0 */
        vpxor   %ymm1, %ymm1, %ymm1     /* acc1 */
.Lk1:
        cmpq    %r13, %rcx
        jge     .Lk1d
        vbroadcastsd (%rsi,%rcx,8), %ymm2      /* a = A[i][k]               */
        vmovupd (%rdx), %ymm3                  /* B[k][j..j+3]              */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm4                /* B[k][j+4..j+7]            */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r14, %rdx                     /* next row of B             */
        incq    %rcx
        jmp     .Lk1
.Lk1d:
        vmulpd  %ymm13, %ymm0, %ymm0           /* * alpha                   */
        vmulpd  %ymm13, %ymm1, %ymm1
        vmovupd %ymm0, (%r9,%r10)              /* tmp[i][j..j+3]            */
        vmovupd %ymm1, 32(%r9,%r10)            /* tmp[i][j+4..j+7]          */
        addq    $64, %r10
        jmp     .Lj1

        /* -------- tail: 1..7 remaining columns, masked -------- */
.Ltail1:
        movq    %rax, %r8
        shrq    $3, %r8                 /* r8 = rem (1..7)                   */
        xorl    %r11d, %r11d            /* idx2 = 0                          */
        cmpq    $4, %r8
        jbe     .Lm1
        leaq    -4(%r8), %r11           /* idx2 = rem - 4                    */
.Lm1:
        movq    %r8, %rax               /* idx1 = min(rem,4)                 */
        cmpq    $4, %rax
        jbe     .Lm2
        movl    $4, %eax
.Lm2:
        shlq    $5, %rax
        shlq    $5, %r11
        leaq    mask_tab(%rip), %r8
        vmovupd (%r8,%rax), %ymm5       /* mask1 for the first 4 lanes       */
        vmovupd (%r8,%r11), %ymm6       /* mask2 for the last  up to 3 lanes */

        leaq    (%rbp,%r10), %rdx       /* B + j                             */
        xorl    %ecx, %ecx
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
.Lk1t:
        cmpq    %r13, %rcx
        jge     .Lk1td
        vbroadcastsd (%rsi,%rcx,8), %ymm2      /* a = A[i][k]               */
        vmaskmovpd (%rdx), %ymm5, %ymm3        /* masked B[k][j..j+3]       */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmaskmovpd 32(%rdx), %ymm6, %ymm4      /* masked B[k][j+4..j+7]     */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r14, %rdx
        incq    %rcx
        jmp     .Lk1t
.Lk1td:
        vmulpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm1, %ymm1
        vmaskmovpd %ymm0, %ymm5, (%r9,%r10)    /* tmp[i][j..]               */
        vmaskmovpd %ymm1, %ymm6, 32(%r9,%r10)

.Lnxt1:
        addq    %r14, %r9                       /* next row of tmp          */
        leaq    (,%r13,8), %rax
        addq    %rax, %rsi                      /* next row of A            */
        incq    %rdi
        cmpq    %r15, %rdi
        jl      .Li1

        /* ==================================================================
           Phase 2 :  D = beta * D + tmp * C

           for every i :  for every j block of 8 columns
                              acc = beta * D[i][j..]
                              acc += tmp[i][k] * C[k][j..]  (k = 0..nj-1)
                              D[i][j..] = acc
           Columns j with (nl-j) mod 8 != 0 are handled with masked
           loads/stores.  The accumulation order matches the naive loop.
           ================================================================== */
.Lph2:
        movq    %r14, %r13
        shrq    $3, %r13                /* r13 = nj  (k count in phase 2)    */
        movq    64(%rsp), %rbp          /* rbp = C (base)                    */
        movq    72(%rsp), %rsi          /* rsi = D row pointer (walks)       */
        movq    %rbx, %r9               /* r9  = tmp row pointer (walks)     */
        xorl    %edi, %edi              /* rdi = i                           */
        cmpq    %r15, %rdi
        jge     .Ldone

.Li2:
        xorl    %r10d, %r10d            /* r10 = byte offset inside the row  */
.Lj2:
        movq    %r12, %rax
        subq    %r10, %rax              /* remaining bytes in the D row      */
        jz      .Lnxt2
        cmpq    $64, %rax
        jb      .Ltail2

        /* -------- 8 columns -------- */
        leaq    (%rbp,%r10), %rdx       /* rdx = C + j                       */
        xorl    %ecx, %ecx              /* ecx = k                           */
        vmovupd (%rsi,%r10), %ymm0
        vmulpd  %ymm12, %ymm0, %ymm0    /* beta * D[i][j..j+3]               */
        vmovupd 32(%rsi,%r10), %ymm1
        vmulpd  %ymm12, %ymm1, %ymm1    /* beta * D[i][j+4..j+7]             */
.Lk2:
        cmpq    %r13, %rcx
        jge     .Lk2d
        vbroadcastsd (%r9,%rcx,8), %ymm2      /* a = tmp[i][k]               */
        vmovupd (%rdx), %ymm3                  /* C[k][j..j+3]              */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm4                /* C[k][j+4..j+7]            */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r12, %rdx                     /* next row of C             */
        incq    %rcx
        jmp     .Lk2
.Lk2d:
        vmovupd %ymm0, (%rsi,%r10)             /* D[i][j..j+3]              */
        vmovupd %ymm1, 32(%rsi,%r10)           /* D[i][j+4..j+7]            */
        addq    $64, %r10
        jmp     .Lj2

        /* -------- tail: 1..7 remaining columns, masked -------- */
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
        vmovupd (%r8,%rax), %ymm5       /* mask1                             */
        vmovupd (%r8,%r11), %ymm6       /* mask2                             */

        vmaskmovpd (%rsi,%r10), %ymm5, %ymm0    /* beta * D[i][j..]          */
        vmulpd  %ymm12, %ymm0, %ymm0
        vmaskmovpd 32(%rsi,%r10), %ymm6, %ymm1
        vmulpd  %ymm12, %ymm1, %ymm1

        leaq    (%rbp,%r10), %rdx       /* C + j                             */
        xorl    %ecx, %ecx
.Lk2t:
        cmpq    %r13, %rcx
        jge     .Lk2td
        vbroadcastsd (%r9,%rcx,8), %ymm2      /* a = tmp[i][k]               */
        vmaskmovpd (%rdx), %ymm5, %ymm3        /* masked C[k][j..j+3]       */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmaskmovpd 32(%rdx), %ymm6, %ymm4      /* masked C[k][j+4..j+7]     */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r12, %rdx
        incq    %rcx
        jmp     .Lk2t
.Lk2td:
        vmaskmovpd %ymm0, %ymm5, (%rsi,%r10)   /* D[i][j..]                 */
        vmaskmovpd %ymm1, %ymm6, 32(%rsi,%r10)

.Lnxt2:
        addq    %r12, %rsi                      /* next row of D            */
        addq    %r14, %r9                       /* next row of tmp          */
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

/* mask tables: index i (0..4) selects i active elements of a 4-wide vector */
        .section .rodata
        .align  32
mask_tab:
        .quad   0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff /* dummy base */
        .quad   0, 0, 0, 0
        .quad   0xffffffffffffffff, 0, 0, 0
        .quad   0xffffffffffffffff, 0xffffffffffffffff, 0, 0
        .quad   0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff, 0
        .quad   0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff

        .section .note.GNU-stack,"",@progbits
