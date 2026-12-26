/* call-id: 381020 */
/*
 * trmm - triangular matrix-multiply / scale, x86-64 System V, GNU as (AT&T).
 *
 *   void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computed result (B overwritten in place):
 *
 *   for i = 0 .. m-1 (ascending):
 *       B[i][j] = alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
 *
 * A is m x m unit lower triangular, row-major; only entries A[k][i] with
 * k > i are ever read (diagonal and upper part are ignored).  B is m x n,
 * row-major.  Since row i only reads rows k > i, which have not been
 * written yet when rows are processed in ascending order, the update can
 * be done fully in place and still uses the original values, exactly as
 * the definition requires.
 *
 * Per row i, for every 4-double chunk of columns:
 *     acc = B[i][j..j+3]
 *     for k = i+1 .. m-1:  acc += A[k][i] * B[k][j..j+3]
 *     store alpha * acc
 * The column loop is split into groups of 4 x 256-bit chunks (independent
 * accumulator chains), single chunks, and a scalar tail for n % 4 elements.
 *
 * Registers: rdi=m  rsi=n  xmm0=alpha  rdx=A  rcx=B.
 * Uses only AVX (256-bit) and VEX.128 scalar instructions; no FMA3, no AVX512.
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp

        /* stash alpha and broadcast it into all lanes of ymm15 */
        vmovsd  %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm15

        mov     %rcx, %rbx                  /* rbx = &B[i][0], i = 0      */
        mov     %rdx, %r12                  /* r12 = A + i*(8m), i = 0    */
        mov     %rdi, %r13
        shl     $3, %r13                    /* r13 = 8*m : A row stride   */
        mov     %rsi, %rbp
        shl     $3, %rbp                    /* rbp = 8*n : B row stride   */

        mov     %rsi, %r14
        shr     $4, %r14                    /* r14 = ng : full 16-double groups     */
        mov     %rsi, %rdx
        shr     $2, %rdx
        and     $3, %rdx                    /* rdx = nch : leftover 4-double chunks */

        xor     %r8d, %r8d                  /* i = 0 */
.Lrow:                                      /* ============ B row i ============ */
        xor     %r10, %r10                  /* group index t */
.Lgrp_loop:
        cmp     %r14, %r10
        jae     .Lgrp_done
        mov     %r10, %rax
        shl     $7, %rax                    /* byte offset t*128 */
        add     %rbx, %rax                  /* rax = &B[i][16t] */
        mov     %rax, %rcx                  /* rcx = store base */
        vmovupd (%rax), %ymm8               /* acc  = B[i][..] */
        vmovupd 32(%rax), %ymm9
        vmovupd 64(%rax), %ymm10
        vmovupd 96(%rax), %ymm11
        add     %rbp, %rax                  /* rax = &B[i+1][16t] */
        lea     (%r12,%r13,1), %r15
        lea     (%r15,%r8,8), %r15          /* r15 = &A[i+1][i] */
        mov     %rdi, %r9
        sub     %r8, %r9
        dec     %r9                         /* r9 = kcount = m-1-i */
        jz      .Lgk_done
.Lgk:
        vbroadcastsd (%r15), %ymm0          /* A[k][i] in all lanes */
        vmovupd (%rax), %ymm1
        vmovupd 32(%rax), %ymm2
        vmovupd 64(%rax), %ymm3
        vmovupd 96(%rax), %ymm4
        vmulpd  %ymm0, %ymm1, %ymm1         /* A[k][i] * B[k][..] */
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm8, %ymm8         /* acc += ... */
        vaddpd  %ymm2, %ymm9, %ymm9
        vaddpd  %ymm3, %ymm10, %ymm10
        vaddpd  %ymm4, %ymm11, %ymm11
        add     %r13, %r15                  /* next A[k][i] (down the column) */
        add     %rbp, %rax                  /* next B row k */
        dec     %r9
        jnz     .Lgk
.Lgk_done:
        vmulpd  %ymm15, %ymm8, %ymm8        /* multiply by alpha */
        vmulpd  %ymm15, %ymm9, %ymm9
        vmulpd  %ymm15, %ymm10, %ymm10
        vmulpd  %ymm15, %ymm11, %ymm11
        vmovupd %ymm8, (%rcx)               /* store back into row i */
        vmovupd %ymm9, 32(%rcx)
        vmovupd %ymm10, 64(%rcx)
        vmovupd %ymm11, 96(%rcx)
        inc     %r10
        jmp     .Lgrp_loop
.Lgrp_done:
        /* ===== single 4-double chunks (n mod 16 leftovers) ===== */
        mov     %rbx, %rcx                  /* rcx = &B[i][0] */
        mov     %r14, %rax
        shl     $7, %rax
        add     %rax, %rcx                  /* rcx = &B[i][16*ng] */
        mov     %rdx, %r11
        test    %r11, %r11                  /* any leftover chunks? */
        jz      .Lchk_done
.Lchk:
        vmovupd (%rcx), %ymm8               /* acc = B[i][..] */
        lea     (%rcx,%rbp,1), %rax         /* rax = &B[i+1][j] */
        lea     (%r12,%r13,1), %r15
        lea     (%r15,%r8,8), %r15          /* r15 = &A[i+1][i] */
        mov     %rdi, %r9
        sub     %r8, %r9
        dec     %r9                         /* kcount = m-1-i */
        jz      .Lck_done
.Lck:
        vbroadcastsd (%r15), %ymm0
        vmovupd (%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm8, %ymm8
        add     %r13, %r15
        add     %rbp, %rax
        dec     %r9
        jnz     .Lck
.Lck_done:
        vmulpd  %ymm15, %ymm8, %ymm8
        vmovupd %ymm8, (%rcx)
        add     $32, %rcx
        dec     %r11
        jnz     .Lchk
.Lchk_done:
        /* ===== scalar tail (last n&3 columns) ===== */
        mov     %rsi, %r11
        and     $3, %r11
        test    %r11, %r11
        jz      .Lsc_done
.Lsc:
        vmovsd  (%rcx), %xmm6               /* acc = B[i][j] */
        lea     (%rcx,%rbp,1), %rax         /* rax = &B[i+1][j] */
        lea     (%r12,%r13,1), %r15
        lea     (%r15,%r8,8), %r15          /* r15 = &A[i+1][i] */
        mov     %rdi, %r9
        sub     %r8, %r9
        dec     %r9                         /* kcount = m-1-i */
        jz      .Lsk_done
.Lsk:
        vmovsd  (%r15), %xmm0               /* A[k][i] */
        vmovsd  (%rax), %xmm1               /* B[k][j] */
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6         /* acc += A[k][i]*B[k][j] */
        add     %r13, %r15
        add     %rbp, %rax
        dec     %r9
        jnz     .Lsk
.Lsk_done:
        vmulsd  %xmm15, %xmm6, %xmm6        /* multiply by alpha */
        vmovsd  %xmm6, (%rcx)
        add     $8, %rcx
        dec     %r11
        jnz     .Lsc
.Lsc_done:
        /* advance to the next row */
        add     %rbp, %rbx                  /* &B[i+1][0] */
        add     %r13, %r12                  /* A + (i+1)*8m */
        inc     %r8
        cmp     %rdi, %r8
        jb      .Lrow

        vzeroupper
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
