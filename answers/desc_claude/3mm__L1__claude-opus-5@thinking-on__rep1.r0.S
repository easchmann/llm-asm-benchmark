/* call-id: 302011
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   E(ni x nj) = A(ni x nk) * B(nk x nj)
 *   F(nj x nl) = C(nj x nm) * D(nm x nl)
 *   G(ni x nl) = E(ni x nj) * F(nj x nl)
 *
 * Register-blocked (4 rows x 8 cols) AVX kernel, no FMA, no AVX-512.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------
 * MM mv, nv, kv, av, bv, cv
 *
 *   C[mv x nv] = A[mv x kv] * B[kv x nv]
 *
 * all six arguments are memory operands (rsp-relative locals holding
 * the sizes / pointers).  rsp is never modified inside the macro.
 *
 * register use:
 *   r14 = row(-block) counter       r10 = K
 *   r11 = A + i*K*8                 r15 = Cdst + i*N*8
 *   rbx = B base                    r9  = B + joff
 *   rax = Cdst + i*N*8 + joff       rcx = columns remaining
 *   rdx = A + i*K*8 + k*8           rdi = B + joff + k*N*8
 *   rsi = k counter
 *   r12 = N*8   r13 = K*8   r8 = 3*N*8   rbp = 3*K*8
 * ------------------------------------------------------------------ */
.macro MM mv, nv, kv, av, bv, cv
        mov     \nv, %r12
        shl     $3, %r12                /* N*8  */
        mov     \kv, %r10               /* K    */
        mov     %r10, %r13
        shl     $3, %r13                /* K*8  */
        lea     (%r12,%r12,2), %r8      /* 3*N*8 */
        lea     (%r13,%r13,2), %rbp     /* 3*K*8 */
        mov     \av, %r11
        mov     \bv, %rbx
        mov     \cv, %r15

        /* ---------------- part A : blocks of 4 rows ---------------- */
        mov     \mv, %r14
        shr     $2, %r14
        jz      0f

1:      /* new 4-row block */
        mov     %rbx, %r9
        mov     %r15, %rax
        mov     \nv, %rcx

2:      /* ---- 4 x 8 ---- */
        cmp     $8, %rcx
        jb      3f
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        mov     %r10, %rsi
        mov     %r9,  %rdi
        mov     %r11, %rdx
6:
        vmovupd (%rdi), %ymm8
        vmovupd 32(%rdi), %ymm9
        vbroadcastsd (%rdx), %ymm10
        vbroadcastsd (%rdx,%r13,1), %ymm11
        vbroadcastsd (%rdx,%r13,2), %ymm12
        vbroadcastsd (%rdx,%rbp,1), %ymm13
        vmulpd  %ymm8, %ymm10, %ymm14
        vmulpd  %ymm9, %ymm10, %ymm15
        vaddpd  %ymm14, %ymm0, %ymm0
        vaddpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm11, %ymm14
        vmulpd  %ymm9, %ymm11, %ymm15
        vaddpd  %ymm14, %ymm2, %ymm2
        vaddpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm12, %ymm14
        vmulpd  %ymm9, %ymm12, %ymm15
        vaddpd  %ymm14, %ymm4, %ymm4
        vaddpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm13, %ymm14
        vmulpd  %ymm9, %ymm13, %ymm15
        vaddpd  %ymm14, %ymm6, %ymm6
        vaddpd  %ymm15, %ymm7, %ymm7
        add     $8, %rdx
        add     %r12, %rdi
        dec     %rsi
        jne     6b
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        vmovupd %ymm2, (%rax,%r12,1)
        vmovupd %ymm3, 32(%rax,%r12,1)
        vmovupd %ymm4, (%rax,%r12,2)
        vmovupd %ymm5, 32(%rax,%r12,2)
        vmovupd %ymm6, (%rax,%r8,1)
        vmovupd %ymm7, 32(%rax,%r8,1)
        add     $64, %rax
        add     $64, %r9
        sub     $8, %rcx
        jmp     2b

3:      /* ---- 4 x 4 ---- */
        cmp     $4, %rcx
        jb      4f
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        mov     %r10, %rsi
        mov     %r9,  %rdi
        mov     %r11, %rdx
7:
        vmovupd (%rdi), %ymm8
        vbroadcastsd (%rdx), %ymm10
        vbroadcastsd (%rdx,%r13,1), %ymm11
        vbroadcastsd (%rdx,%r13,2), %ymm12
        vbroadcastsd (%rdx,%rbp,1), %ymm13
        vmulpd  %ymm8, %ymm10, %ymm10
        vmulpd  %ymm8, %ymm11, %ymm11
        vmulpd  %ymm8, %ymm12, %ymm12
        vmulpd  %ymm8, %ymm13, %ymm13
        vaddpd  %ymm10, %ymm0, %ymm0
        vaddpd  %ymm11, %ymm1, %ymm1
        vaddpd  %ymm12, %ymm2, %ymm2
        vaddpd  %ymm13, %ymm3, %ymm3
        add     $8, %rdx
        add     %r12, %rdi
        dec     %rsi
        jne     7b
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, (%rax,%r12,1)
        vmovupd %ymm2, (%rax,%r12,2)
        vmovupd %ymm3, (%rax,%r8,1)
        add     $32, %rax
        add     $32, %r9
        sub     $4, %rcx

4:      /* ---- 4 x 1 ---- */
        test    %rcx, %rcx
        jz      5f
8:
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        mov     %r10, %rsi
        mov     %r9,  %rdi
        mov     %r11, %rdx
9:
        vmovsd  (%rdi), %xmm8
        vmovsd  (%rdx), %xmm10
        vmovsd  (%rdx,%r13,1), %xmm11
        vmovsd  (%rdx,%r13,2), %xmm12
        vmovsd  (%rdx,%rbp,1), %xmm13
        vmulsd  %xmm8, %xmm10, %xmm10
        vmulsd  %xmm8, %xmm11, %xmm11
        vmulsd  %xmm8, %xmm12, %xmm12
        vmulsd  %xmm8, %xmm13, %xmm13
        vaddsd  %xmm10, %xmm0, %xmm0
        vaddsd  %xmm11, %xmm1, %xmm1
        vaddsd  %xmm12, %xmm2, %xmm2
        vaddsd  %xmm13, %xmm3, %xmm3
        add     $8, %rdx
        add     %r12, %rdi
        dec     %rsi
        jne     9b
        vmovsd  %xmm0, (%rax)
        vmovsd  %xmm1, (%rax,%r12,1)
        vmovsd  %xmm2, (%rax,%r12,2)
        vmovsd  %xmm3, (%rax,%r8,1)
        add     $8, %rax
        add     $8, %r9
        dec     %rcx
        jnz     8b

5:      /* advance 4 rows */
        lea     (%r11,%r13,4), %r11
        lea     (%r15,%r12,4), %r15
        dec     %r14
        jnz     1b

        /* ---------------- part B : leftover rows ---------------- */
0:
        mov     \mv, %r14
        and     $3, %r14
        jz      0f

1:      /* new single row */
        mov     %rbx, %r9
        mov     %r15, %rax
        mov     \nv, %rcx

2:      /* ---- 1 x 8 ---- */
        cmp     $8, %rcx
        jb      3f
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        mov     %r10, %rsi
        mov     %r9,  %rdi
        mov     %r11, %rdx
6:
        vbroadcastsd (%rdx), %ymm10
        vmulpd  (%rdi), %ymm10, %ymm8
        vmulpd  32(%rdi), %ymm10, %ymm9
        vaddpd  %ymm8, %ymm0, %ymm0
        vaddpd  %ymm9, %ymm1, %ymm1
        add     $8, %rdx
        add     %r12, %rdi
        dec     %rsi
        jne     6b
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        add     $64, %rax
        add     $64, %r9
        sub     $8, %rcx
        jmp     2b

3:      /* ---- 1 x 4 ---- */
        cmp     $4, %rcx
        jb      4f
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %r10, %rsi
        mov     %r9,  %rdi
        mov     %r11, %rdx
7:
        vbroadcastsd (%rdx), %ymm10
        vmulpd  (%rdi), %ymm10, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        add     $8, %rdx
        add     %r12, %rdi
        dec     %rsi
        jne     7b
        vmovupd %ymm0, (%rax)
        add     $32, %rax
        add     $32, %r9
        sub     $4, %rcx

4:      /* ---- 1 x 1 ---- */
        test    %rcx, %rcx
        jz      5f
8:
        vxorpd  %xmm0, %xmm0, %xmm0
        mov     %r10, %rsi
        mov     %r9,  %rdi
        mov     %r11, %rdx
9:
        vmovsd  (%rdx), %xmm10
        vmulsd  (%rdi), %xmm10, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0
        add     $8, %rdx
        add     %r12, %rdi
        dec     %rsi
        jne     9b
        vmovsd  %xmm0, (%rax)
        add     $8, %rax
        add     $8, %r9
        dec     %rcx
        jnz     8b

5:      /* advance 1 row */
        add     %r13, %r11
        add     %r12, %r15
        dec     %r14
        jnz     1b
0:
.endm

/* ------------------------------------------------------------------ */
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $128, %rsp

        /* locals:
         *   0:ni  8:nj 16:nk 24:nl 32:nm
         *  40:E  48:F  56:G  64:A  72:B  80:C  88:D
         * incoming stack args: 184:A 192:B 200:F 208:C 216:D 224:G
         */
        mov     %rdi, 0(%rsp)           /* ni */
        mov     %rsi, 8(%rsp)           /* nj */
        mov     %rdx, 16(%rsp)          /* nk */
        mov     %rcx, 24(%rsp)          /* nl */
        mov     %r8,  32(%rsp)          /* nm */
        mov     %r9,  40(%rsp)          /* E  */
        mov     184(%rsp), %rax
        mov     %rax, 64(%rsp)          /* A  */
        mov     192(%rsp), %rax
        mov     %rax, 72(%rsp)          /* B  */
        mov     200(%rsp), %rax
        mov     %rax, 48(%rsp)          /* F  */
        mov     208(%rsp), %rax
        mov     %rax, 80(%rsp)          /* C  */
        mov     216(%rsp), %rax
        mov     %rax, 88(%rsp)          /* D  */
        mov     224(%rsp), %rax
        mov     %rax, 56(%rsp)          /* G  */

        /* E(ni x nj) = A(ni x nk) * B(nk x nj) */
        MM      0(%rsp), 8(%rsp), 16(%rsp), 64(%rsp), 72(%rsp), 40(%rsp)

        /* F(nj x nl) = C(nj x nm) * D(nm x nl) */
        MM      8(%rsp), 24(%rsp), 32(%rsp), 80(%rsp), 88(%rsp), 48(%rsp)

        /* G(ni x nl) = E(ni x nj) * F(nj x nl) */
        MM      0(%rsp), 24(%rsp), 8(%rsp), 40(%rsp), 48(%rsp), 56(%rsp)

        vzeroupper
        add     $128, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
