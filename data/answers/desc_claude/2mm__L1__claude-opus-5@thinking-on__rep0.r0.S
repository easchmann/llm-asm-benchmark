/* 2mm kernel:  tmp = alpha*A*B ;  D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV:  rdi=ni rsi=nj rdx=nk rcx=nl
 *        xmm0=alpha xmm1=beta
 *        r8=tmp  r9=A
 *        16(%rbp)=B  24(%rbp)=C  32(%rbp)=D   (after standard frame setup)
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text

/* ---------------------------------------------------------------
 * AXPY1:  dst[j] += a0 * src[j]   for j = 0 .. rcx-1
 *   rax = dst pointer, rbx = src pointer, rcx = count
 *   ymm1 = broadcast a0
 *   clobbers rax, rbx, rcx, ymm4, ymm5
 * --------------------------------------------------------------- */
.macro AXPY1
        .p2align 4
.Lax1_8\@:
        cmp     $8, %rcx
        jl      .Lax1_4\@
        vmulpd  (%rbx), %ymm1, %ymm4
        vmulpd  32(%rbx), %ymm1, %ymm5
        vaddpd  (%rax), %ymm4, %ymm4
        vaddpd  32(%rax), %ymm5, %ymm5
        vmovupd %ymm4, (%rax)
        vmovupd %ymm5, 32(%rax)
        add     $64, %rax
        add     $64, %rbx
        sub     $8, %rcx
        jmp     .Lax1_8\@
.Lax1_4\@:
        cmp     $4, %rcx
        jl      .Lax1_1\@
        vmulpd  (%rbx), %ymm1, %ymm4
        vaddpd  (%rax), %ymm4, %ymm4
        vmovupd %ymm4, (%rax)
        add     $32, %rax
        add     $32, %rbx
        sub     $4, %rcx
.Lax1_1\@:
        test    %rcx, %rcx
        jle     .Lax1_d\@
.Lax1_1l\@:
        vmulsd  (%rbx), %xmm1, %xmm4
        vaddsd  (%rax), %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        add     $8, %rax
        add     $8, %rbx
        dec     %rcx
        jnz     .Lax1_1l\@
.Lax1_d\@:
.endm

/* ---------------------------------------------------------------
 * AXPY2:  dst[j] += a0*src[j] + a1*src[j + stride/8]
 *   rax = dst pointer, rbx = src pointer, rcx = count
 *   r14 = byte stride between the two source rows
 *   ymm1 = broadcast a0, ymm3 = broadcast a1
 *   clobbers rax, rbx, rcx, ymm4..ymm7
 * --------------------------------------------------------------- */
.macro AXPY2
        .p2align 4
.Lax2_8\@:
        cmp     $8, %rcx
        jl      .Lax2_4\@
        vmulpd  (%rbx), %ymm1, %ymm4
        vmulpd  32(%rbx), %ymm1, %ymm5
        vmulpd  (%rbx,%r14), %ymm3, %ymm6
        vmulpd  32(%rbx,%r14), %ymm3, %ymm7
        vaddpd  (%rax), %ymm4, %ymm4
        vaddpd  32(%rax), %ymm5, %ymm5
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm5, %ymm5
        vmovupd %ymm4, (%rax)
        vmovupd %ymm5, 32(%rax)
        add     $64, %rax
        add     $64, %rbx
        sub     $8, %rcx
        jmp     .Lax2_8\@
.Lax2_4\@:
        cmp     $4, %rcx
        jl      .Lax2_1\@
        vmulpd  (%rbx), %ymm1, %ymm4
        vmulpd  (%rbx,%r14), %ymm3, %ymm6
        vaddpd  (%rax), %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, (%rax)
        add     $32, %rax
        add     $32, %rbx
        sub     $4, %rcx
.Lax2_1\@:
        test    %rcx, %rcx
        jle     .Lax2_d\@
.Lax2_1l\@:
        vmulsd  (%rbx), %xmm1, %xmm4
        vmulsd  (%rbx,%r14), %xmm3, %xmm6
        vaddsd  (%rax), %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        add     $8, %rax
        add     $8, %rbx
        dec     %rcx
        jnz     .Lax2_1l\@
.Lax2_d\@:
.endm

        .globl  mm2
        .type   mm2, @function
mm2:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp                /* locals: -48(%rbp)=nl, -56(%rbp)=ni */

        vbroadcastsd %xmm0, %ymm14       /* alpha */
        vbroadcastsd %xmm1, %ymm15       /* beta  */

        mov     %rcx, -48(%rbp)          /* nl */
        mov     %rdi, -56(%rbp)          /* ni */

/* =============================================================
 * Phase 1:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 * =============================================================
 *   rdi = i counter      rsi = nj        rdx = nk
 *   r8  = tmp base       r9  = A ptr (k) r10 = B base
 *   r11 = tmp row        r12 = A row     r13 = B row (k)
 *   r14 = nj*8           r15 = k counter
 */
        mov     16(%rbp), %r10           /* B */
        mov     %r8,  %r11               /* tmp row */
        mov     %r9,  %r12               /* A row   */
        lea     0(,%rsi,8), %r14         /* nj*8    */

        .p2align 4
.Li1:
        /* ---- zero tmp row ---- */
        vxorpd  %xmm0, %xmm0, %xmm0
        mov     %r11, %rax
        mov     %rsi, %rcx
        .p2align 4
.Lz_4:
        cmp     $4, %rcx
        jl      .Lz_1
        vmovupd %ymm0, (%rax)
        add     $32, %rax
        sub     $4, %rcx
        jmp     .Lz_4
.Lz_1:
        test    %rcx, %rcx
        jle     .Lz_d
.Lz_1l:
        vmovsd  %xmm0, (%rax)
        add     $8, %rax
        dec     %rcx
        jnz     .Lz_1l
.Lz_d:
        mov     %rdx, %r15               /* k = nk */
        mov     %r10, %r13               /* B row  */
        mov     %r12, %r9                /* A elem ptr */

        .p2align 4
.Lk1:
        cmp     $2, %r15
        jl      .Lk1_tail
        vbroadcastsd (%r9), %ymm1
        vbroadcastsd 8(%r9), %ymm3
        vmulpd  %ymm14, %ymm1, %ymm1     /* alpha*A[i][k]   */
        vmulpd  %ymm14, %ymm3, %ymm3     /* alpha*A[i][k+1] */
        mov     %r11, %rax
        mov     %r13, %rbx
        mov     %rsi, %rcx
        AXPY2
        add     $16, %r9
        lea     (%r13,%r14,2), %r13
        sub     $2, %r15
        jmp     .Lk1
.Lk1_tail:
        test    %r15, %r15
        jle     .Lk1_d
        vbroadcastsd (%r9), %ymm1
        vmulpd  %ymm14, %ymm1, %ymm1
        mov     %r11, %rax
        mov     %r13, %rbx
        mov     %rsi, %rcx
        AXPY1
.Lk1_d:
        add     %r14, %r11               /* tmp row += nj*8 */
        lea     0(,%rdx,8), %rax
        add     %rax, %r12               /* A row  += nk*8  */
        dec     %rdi
        jnz     .Li1

/* =============================================================
 * Phase 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 * =============================================================
 *   rdi = i counter      rsi = nj (k bound)
 *   r9  = tmp elem ptr   r10 = C base    r11 = D row
 *   r12 = tmp row        r13 = C row (k) r14 = nl*8
 *   r15 = k counter
 */
        mov     -56(%rbp), %rdi          /* ni */
        mov     24(%rbp), %r10           /* C  */
        mov     32(%rbp), %r11           /* D  */
        mov     %r8, %r12                /* tmp row */
        mov     -48(%rbp), %rax          /* nl */
        lea     0(,%rax,8), %r14         /* nl*8 */

        .p2align 4
.Li2:
        /* ---- D row *= beta ---- */
        mov     %r11, %rax
        mov     -48(%rbp), %rcx
        .p2align 4
.Lb_4:
        cmp     $4, %rcx
        jl      .Lb_1
        vmulpd  (%rax), %ymm15, %ymm0
        vmovupd %ymm0, (%rax)
        add     $32, %rax
        sub     $4, %rcx
        jmp     .Lb_4
.Lb_1:
        test    %rcx, %rcx
        jle     .Lb_d
.Lb_1l:
        vmulsd  (%rax), %xmm15, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %rax
        dec     %rcx
        jnz     .Lb_1l
.Lb_d:
        mov     %rsi, %r15               /* k = nj */
        mov     %r10, %r13               /* C row  */
        mov     %r12, %r9                /* tmp elem ptr */

        .p2align 4
.Lk2:
        cmp     $2, %r15
        jl      .Lk2_tail
        vbroadcastsd (%r9), %ymm1
        vbroadcastsd 8(%r9), %ymm3
        mov     %r11, %rax
        mov     %r13, %rbx
        mov     -48(%rbp), %rcx
        AXPY2
        add     $16, %r9
        lea     (%r13,%r14,2), %r13
        sub     $2, %r15
        jmp     .Lk2
.Lk2_tail:
        test    %r15, %r15
        jle     .Lk2_d
        vbroadcastsd (%r9), %ymm1
        mov     %r11, %rax
        mov     %r13, %rbx
        mov     -48(%rbp), %rcx
        AXPY1
.Lk2_d:
        add     %r14, %r11               /* D row  += nl*8 */
        lea     0(,%rsi,8), %rax
        add     %rax, %r12               /* tmp row += nj*8 */
        dec     %rdi
        jnz     .Li2

        vzeroupper
        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
