/* call-id: 537061 */
/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)
   rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
   stack: 8(%rsp)=tmp 16(%rsp)=A 24(%rsp)=B 32(%rsp)=C 40(%rsp)=D
*/
        .text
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
        sub     $64, %rsp

        /* load stack args (relative to rbp: return addr at 8, args from 16) */
        mov     16(%rbp), %r8           /* tmp */
        mov     24(%rbp), %r9           /* A   */
        mov     32(%rbp), %r10          /* B   */
        mov     40(%rbp), %r11          /* C   */
        mov     48(%rbp), %rbx          /* D   */

        /* save everything in local frame */
        mov     %rdi, -56(%rbp)         /* ni */
        mov     %rsi, -64(%rbp)         /* nj */
        mov     %rdx, -72(%rbp)         /* nk */
        mov     %rcx, -80(%rbp)         /* nl */
        mov     %r8,  -88(%rbp)         /* tmp */
        mov     %r9,  -96(%rbp)         /* A */
        mov     %r10, -104(%rbp)        /* B */
        mov     %r11, -112(%rbp)        /* C */
        mov     %rbx, -120(%rbp)        /* D */
        vmovsd  %xmm0, -128(%rbp)       /* alpha */
        vmovsd  %xmm1, -136(%rbp)       /* beta  */

/* ================= Phase 1: tmp = alpha * A * B ================= */
/* tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
   Loop order i, k, j so the inner loop is contiguous over j.
   tmp row i is first zeroed, accumulate A[i][k]*B[k][*], then scale by alpha. */

        mov     -56(%rbp), %r12         /* i counter = ni */
        xor     %r13, %r13              /* i = 0 */

.Lp1_i:
        /* ptmp = tmp + i*nj  */
        mov     %r13, %rax
        imul    -64(%rbp), %rax
        shl     $3, %rax
        add     -88(%rbp), %rax
        mov     %rax, -16(%rbp)         /* ptmp */

        /* zero tmp row: nj doubles */
        mov     -64(%rbp), %rcx
        mov     %rax, %rdi
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %ymm2, %ymm2, %ymm2
.Lzero_loop4:
        cmp     $4, %rcx
        jl      .Lzero_loop1
        vmovupd %ymm2, (%rdi)
        add     $32, %rdi
        sub     $4, %rcx
        jmp     .Lzero_loop4
.Lzero_loop1:
        test    %rcx, %rcx
        jle     .Lzero_done
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        dec     %rcx
        jmp     .Lzero_loop1
.Lzero_done:

        /* pA = A + i*nk */
        mov     %r13, %rax
        imul    -72(%rbp), %rax
        shl     $3, %rax
        add     -96(%rbp), %rax
        mov     %rax, -24(%rbp)         /* pA */

        mov     -104(%rbp), %r14        /* pB = B (row k=0) */
        mov     -72(%rbp), %r15         /* k counter = nk */
        test    %r15, %r15
        jle     .Lp1_scale

.Lp1_k:
        /* a = pA[k] ; broadcast */
        mov     -24(%rbp), %rax
        vbroadcastsd (%rax), %ymm1
        add     $8, %rax
        mov     %rax, -24(%rbp)

        /* inner over j: tmp[j] += a * B[k][j] */
        mov     -16(%rbp), %rdi         /* ptmp */
        mov     %r14, %rsi              /* pB row */
        mov     -64(%rbp), %rcx         /* nj */

.Lp1_j16:
        cmp     $16, %rcx
        jl      .Lp1_j4
        vmovupd (%rsi), %ymm3
        vmovupd 32(%rsi), %ymm4
        vmovupd 64(%rsi), %ymm5
        vmovupd 96(%rsi), %ymm6
        vmovupd (%rdi), %ymm7
        vmovupd 32(%rdi), %ymm8
        vmovupd 64(%rdi), %ymm9
        vmovupd 96(%rdi), %ymm10
        vfmadd231pd %ymm1, %ymm3, %ymm7
        vfmadd231pd %ymm1, %ymm4, %ymm8
        vfmadd231pd %ymm1, %ymm5, %ymm9
        vfmadd231pd %ymm1, %ymm6, %ymm10
        vmovupd %ymm7, (%rdi)
        vmovupd %ymm8, 32(%rdi)
        vmovupd %ymm9, 64(%rdi)
        vmovupd %ymm10, 96(%rdi)
        add     $128, %rsi
        add     $128, %rdi
        sub     $16, %rcx
        jmp     .Lp1_j16

.Lp1_j4:
        cmp     $4, %rcx
        jl      .Lp1_j1
        vmovupd (%rsi), %ymm3
        vmovupd (%rdi), %ymm7
        vfmadd231pd %ymm1, %ymm3, %ymm7
        vmovupd %ymm7, (%rdi)
        add     $32, %rsi
        add     $32, %rdi
        sub     $4, %rcx
        jmp     .Lp1_j4

.Lp1_j1:
        test    %rcx, %rcx
        jle     .Lp1_jdone
        vmovsd  (%rsi), %xmm3
        vmovsd  (%rdi), %xmm7
        vfmadd231sd %xmm1, %xmm3, %xmm7
        vmovsd  %xmm7, (%rdi)
        add     $8, %rsi
        add     $8, %rdi
        dec     %rcx
        jmp     .Lp1_j1
.Lp1_jdone:

        /* pB += nj */
        mov     -64(%rbp), %rax
        shl     $3, %rax
        add     %rax, %r14

        dec     %r15
        jnz     .Lp1_k

.Lp1_scale:
        /* tmp row *= alpha */
        mov     -16(%rbp), %rdi
        mov     -64(%rbp), %rcx
        vbroadcastsd -128(%rbp), %ymm1
        vmovsd  -128(%rbp), %xmm11
.Lp1_s4:
        cmp     $4, %rcx
        jl      .Lp1_s1
        vmovupd (%rdi), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, (%rdi)
        add     $32, %rdi
        sub     $4, %rcx
        jmp     .Lp1_s4
.Lp1_s1:
        test    %rcx, %rcx
        jle     .Lp1_sdone
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi)
        add     $8, %rdi
        dec     %rcx
        jmp     .Lp1_s1
.Lp1_sdone:

        inc     %r13
        dec     %r12
        jnz     .Lp1_i

/* ================= Phase 2: D = beta*D + tmp * C ================= */
/* D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
   Loop order i, (scale D row by beta), j, l. */

        mov     -56(%rbp), %r12         /* ni */
        xor     %r13, %r13              /* i */

.Lp2_i:
        /* pD = D + i*nl */
        mov     %r13, %rax
        imul    -80(%rbp), %rax
        shl     $3, %rax
        add     -120(%rbp), %rax
        mov     %rax, -16(%rbp)         /* pD */

        /* scale D row by beta */
        mov     %rax, %rdi
        mov     -80(%rbp), %rcx
        vbroadcastsd -136(%rbp), %ymm1
        vmovsd  -136(%rbp), %xmm11
.Lp2_b4:
        cmp     $4, %rcx
        jl      .Lp2_b1
        vmovupd (%rdi), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, (%rdi)
        add     $32, %rdi
        sub     $4, %rcx
        jmp     .Lp2_b4
.Lp2_b1:
        test    %rcx, %rcx
        jle     .Lp2_bdone
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi)
        add     $8, %rdi
        dec     %rcx
        jmp     .Lp2_b1
.Lp2_bdone:

        /* ptmp = tmp + i*nj */
        mov     %r13, %rax
        imul    -64(%rbp), %rax
        shl     $3, %rax
        add     -88(%rbp), %rax
        mov     %rax, -24(%rbp)         /* ptmp */

        mov     -112(%rbp), %r14        /* pC = C row j=0 */
        mov     -64(%rbp), %r15         /* j counter = nj */
        test    %r15, %r15
        jle     .Lp2_next

.Lp2_j:
        mov     -24(%rbp), %rax
        vbroadcastsd (%rax), %ymm1
        add     $8, %rax
        mov     %rax, -24(%rbp)

        mov     -16(%rbp), %rdi         /* pD */
        mov     %r14, %rsi              /* pC */
        mov     -80(%rbp), %rcx         /* nl */

.Lp2_l16:
        cmp     $16, %rcx
        jl      .Lp2_l4
        vmovupd (%rsi), %ymm3
        vmovupd 32(%rsi), %ymm4
        vmovupd 64(%rsi), %ymm5
        vmovupd 96(%rsi), %ymm6
        vmovupd (%rdi), %ymm7
        vmovupd 32(%rdi), %ymm8
        vmovupd 64(%rdi), %ymm9
        vmovupd 96(%rdi), %ymm10
        vfmadd231pd %ymm1, %ymm3, %ymm7
        vfmadd231pd %ymm1, %ymm4, %ymm8
        vfmadd231pd %ymm1, %ymm5, %ymm9
        vfmadd231pd %ymm1, %ymm6, %ymm10
        vmovupd %ymm7, (%rdi)
        vmovupd %ymm8, 32(%rdi)
        vmovupd %ymm9, 64(%rdi)
        vmovupd %ymm10, 96(%rdi)
        add     $128, %rsi
        add     $128, %rdi
        sub     $16, %rcx
        jmp     .Lp2_l16

.Lp2_l4:
        cmp     $4, %rcx
        jl      .Lp2_l1
        vmovupd (%rsi), %ymm3
        vmovupd (%rdi), %ymm7
        vfmadd231pd %ymm1, %ymm3, %ymm7
        vmovupd %ymm7, (%rdi)
        add     $32, %rsi
        add     $32, %rdi
        sub     $4, %rcx
        jmp     .Lp2_l4

.Lp2_l1:
        test    %rcx, %rcx
        jle     .Lp2_ldone
        vmovsd  (%rsi), %xmm3
        vmovsd  (%rdi), %xmm7
        vfmadd231sd %xmm1, %xmm3, %xmm7
        vmovsd  %xmm7, (%rdi)
        add     $8, %rsi
        add     $8, %rdi
        dec     %rcx
        jmp     .Lp2_l1
.Lp2_ldone:

        /* pC += nl */
        mov     -80(%rbp), %rax
        shl     $3, %rax
        add     %rax, %r14

        dec     %r15
        jnz     .Lp2_j

.Lp2_next:
        inc     %r13
        dec     %r12
        jnz     .Lp2_i

        vzeroupper
        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
