/* cross_accumulate:  u += K*b ,  v += K^T * c
 *
 * K is n x n column-major (element (i,j) = K[j*n + i]).
 * Column j of K is therefore the contiguous run  K[j*n .. (j+1)*n).
 * Element (j,i) of K is at K[i*n + j], so row i of K is the contiguous run
 * K[i*n .. (i+1)*n).
 *
 * Pass 1:  for each column j :  u[0..n) += b[j] * column_j      (axpy)
 * Pass 2:  for each row    i :  v[i]     += dot(row_i of K, c)
 *
 * GNU as, AT&T syntax, x86-64 System V ABI.  SSE2/AVX/AVX2 only.
 */

        .section        .text
        .globl  cross_accumulate
        .type   cross_accumulate, @function
        .p2align 4
cross_accumulate:
        pushq   %rbx
        pushq   %r13

        /* arguments:  rdi=b  rsi=v  rdx=n  rcx=K  r8=u  r9=c  */
        movq    %rdx, %rbx                  /* rbx = n (kept for both passes) */

        /* ==============================================================
         * Pass 1 : u += K*b   (stream K forwards, column by column)
         * ============================================================== */
        movq    %rcx, %r10                  /* r10 = running ptr into K */
        movq    %rbx, %r11                  /* r11 = columns remaining  */
.Lcol:
        vbroadcastsd (%rdi), %ymm0          /* ymm0 = b[j] in all lanes */
        addq    $8, %rdi                    /* advance b               */
        movq    %r8,  %r13                  /* r13 = running ptr into u */
        movq    %rbx, %rax                  /* rax = elements remaining */

        /* 8 doubles per iteration ---------------------------------- */
.Lu8:
        cmpq    $8, %rax
        jb      .Lu4
        vmovupd (%r10), %ymm1
        vmovupd 32(%r10), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%r13), %ymm1, %ymm3
        vaddpd  32(%r13), %ymm2, %ymm4
        vmovupd %ymm3, (%r13)
        vmovupd %ymm4, 32(%r13)
        addq    $64, %r10
        addq    $64, %r13
        subq    $8, %rax
        jmp     .Lu8

        /* 4 doubles per iteration ---------------------------------- */
.Lu4:
        cmpq    $4, %rax
        jb      .Lu1
        vmovupd (%r10), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r13), %ymm1, %ymm3
        vmovupd %ymm3, (%r13)
        addq    $32, %r10
        addq    $32, %r13
        subq    $4, %rax
        jmp     .Lu8

        /* scalar tail --------------------------------------------- */
.Lu1:
        testq   %rax, %rax
        jz      .Lcol_end
.Lu1d:
        vmovsd  (%r10), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r13), %xmm1, %xmm1
        vmovsd  %xmm1, (%r13)
        addq    $8, %r10
        addq    $8, %r13
        decq    %rax
        jnz     .Lu1d

.Lcol_end:
        decq    %r11
        jnz     .Lcol

        /* ==============================================================
         * Pass 2 : v += K^T*c  (stream K forwards, row by row)
         * v[i] += dot(K[i*n .. i*n+n), c)
         * ============================================================== */
        movq    %rcx, %r10                  /* r10 = running ptr into K */
        movq    %rsi, %r13                  /* r13 = running ptr into v */
        movq    %rbx, %rdi                  /* rdi = rows remaining     */

.Lrow:
        movq    %r9,  %r11                  /* r11 = running ptr into c */
        movq    %rbx, %rax                  /* rax = elements remaining */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        /* 16 doubles per iteration, 4 accumulators ----------------- */
.Lv16:
        cmpq    $16, %rax
        jb      .Lv8
        vmovupd (%r10),  %ymm4
        vmovupd 32(%r10),%ymm5
        vmovupd 64(%r10),%ymm6
        vmovupd 96(%r10),%ymm7
        vmovupd (%r11),  %ymm8
        vmovupd 32(%r11),%ymm9
        vmovupd 64(%r11),%ymm10
        vmovupd 96(%r11),%ymm11
        vmulpd  %ymm8,  %ymm4, %ymm4
        vaddpd  %ymm4,  %ymm0, %ymm0
        vmulpd  %ymm9,  %ymm5, %ymm5
        vaddpd  %ymm5,  %ymm1, %ymm1
        vmulpd  %ymm10, %ymm6, %ymm6
        vaddpd  %ymm6,  %ymm2, %ymm2
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm7,  %ymm3, %ymm3
        addq    $128, %r10
        addq    $128, %r11
        subq    $16, %rax
        jmp     .Lv16

        /* 8 doubles, 2 accumulators -------------------------------- */
.Lv8:
        cmpq    $8, %rax
        jb      .Lv4
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmovupd 32(%r10), %ymm6
        vmovupd 32(%r11), %ymm7
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rax
        jmp     .Lv16

        /* 4 doubles ----------------------------------------------- */
.Lv4:
        cmpq    $4, %rax
        jb      .Lv1
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax
        jmp     .Lv16

        /* scalar tail accumulated in xmm6 ------------------------- */
.Lv1:
        vxorpd  %xmm6, %xmm6, %xmm6
        testq   %rax, %rax
        jz      .Lv_sum
.Lv1d:
        vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Lv1d

        /* horizontal reduction: acc0..acc3 + tail + old v ---------- */
.Lv_sum:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0         /* [a0+a2, a1+a3]         */
        vextractf128 $1, %ymm1, %xmm4
        vaddpd  %xmm4, %xmm1, %xmm1
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0         /* xmm0 = [S0, S1]        */
        vunpckhpd %xmm0, %xmm0, %xmm1       /* xmm1.low = S1          */
        vaddsd  %xmm1, %xmm0, %xmm0         /* total = S0 + S1        */
        vaddsd  %xmm6, %xmm0, %xmm0         /* + scalar tail          */
        vaddsd  (%r13), %xmm0, %xmm0        /* + old v[i]             */
        vmovsd  %xmm0, (%r13)

        addq    $8, %r13                    /* next row of v          */
        decq    %rdi                        /* K has already advanced */
        jnz     .Lrow

        vzeroupper
        popq    %r13
        popq    %rbx
        ret
        .size   cross_accumulate, .-cross_accumulate

        .section        .note.GNU-stack,"",@progbits
