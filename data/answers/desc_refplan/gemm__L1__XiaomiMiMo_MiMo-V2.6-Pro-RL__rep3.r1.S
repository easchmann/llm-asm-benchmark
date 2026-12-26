/* -----------------------------------------------------------------
   gemm:   C <- alpha * A * B + beta * C        (row-major storage)
   A : ni x nk , B : nk x nj , C : ni x nj
   C is read and rewritten in place; the arrays do not overlap.

   Register map (System V):     rdi = rows of C left to process
                                rsi = nj
                                rdx = nk
                                rcx = current row of C
                                r8  = current row of A
                                r9  = B (base, kept for the next row i)
                                r10 = current row of B  (per k)
                                r11 = k
                                rax = column index j
                                rbx = nj & -4  (end of the vector part)
                                r12 = rbx - 8  (last start index of 8-wide loop)
   xmm0 = alpha (untouched), xmm1 = beta (untouched)
   ymm5 = beta broadcast,  ymm2 = alpha*A[i][k] broadcast
   ymm3/4/6/7 = scratch

   NOTE: with AVX/VEX encodings the memory operand of a 3-operand
   instruction is the first operand in AT&T syntax, e.g.
       vmulsd  (mem), %xmm1, %xmm3     /* xmm3 = xmm1 * (mem) */
   ----------------------------------------------------------------- */

        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        pushq   %rbx
        pushq   %r12

        /* ni <= 0: nothing to do (inputs are >= 1, this is just safety) */
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rsi, %rbx
        andq    $-4, %rbx              /* rbx = nj & -4                     */
        leaq    -8(%rbx), %r12         /* last index the 8-wide loop may use */

        /* ymm5 = [beta|beta|beta|beta] */
        vbroadcastsd %xmm1, %ymm5

/* ======================== loop over rows i ======================== */
.Lrow:

        /* --------- C[i][j] <- beta * C[i][j] for all j --------- */
        xorl    %eax, %eax
        cmpq    %r12, %rax
        jg      .Lbeta_vec4            /* fewer than 8 vector columns */
.Lbeta_vec8:
        vmovupd (%rcx,%rax,8), %ymm3
        vmovupd 32(%rcx,%rax,8), %ymm4
        vmulpd  %ymm5, %ymm3, %ymm3
        vmulpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm3, (%rcx,%rax,8)
        vmovupd %ymm4, 32(%rcx,%rax,8)
        addq    $8, %rax
        cmpq    %r12, %rax
        jle     .Lbeta_vec8
.Lbeta_vec4:
        cmpq    %rbx, %rax             /* 0 or 4 columns remain vector */
        jge     .Lbeta_scal
        vmovupd (%rcx,%rax,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
.Lbeta_scal:
        cmpq    %rsi, %rax
        jge     .Lbeta_done
.Lbeta_scal_loop:
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Lbeta_scal_loop
.Lbeta_done:

        /* --- C[i][j] <- C[i][j] + alpha*A[i][k]*B[k][j], k = 0..nk-1 --- */
        xorl    %r11d, %r11d           /* k = 0                           */
        movq    %r9, %r10              /* r10 -> row k of B               */
.Lk_loop:
        cmpq    %rdx, %r11
        jge     .Lk_done

        /* s = alpha * A[i][k] , broadcast over 4 doubles */
        vmulsd  (%r8,%r11,8), %xmm0, %xmm4
        vbroadcastsd %xmm4, %ymm2

        /* prefetch the first line of the next row of B */
        prefetcht0 (%r10,%rsi,8)

        xorl    %eax, %eax
        cmpq    %r12, %rax
        jg      .Lacc_vec4
.Lacc_vec8:
        vmovupd (%rcx,%rax,8), %ymm3
        vmovupd 32(%rcx,%rax,8), %ymm6
        vmovupd (%r10,%rax,8), %ymm4
        vmovupd 32(%r10,%rax,8), %ymm7
        vmulpd  %ymm2, %ymm4, %ymm4
        vmulpd  %ymm2, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm3, (%rcx,%rax,8)
        vmovupd %ymm6, 32(%rcx,%rax,8)
        addq    $8, %rax
        cmpq    %r12, %rax
        jle     .Lacc_vec8
.Lacc_vec4:
        cmpq    %rbx, %rax
        jge     .Lacc_scal
        vmovupd (%rcx,%rax,8), %ymm3
        vmovupd (%r10,%rax,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
.Lacc_scal:
        cmpq    %rsi, %rax
        jge     .Lacc_done
.Lacc_scal_loop:
        vmulsd  (%r10,%rax,8), %xmm2, %xmm4    /* s * B[k][j]             */
        vmovsd  (%rcx,%rax,8), %xmm3           /* C[i][j]                 */
        vaddsd  %xmm4, %xmm3, %xmm3            /* C[i][j] + s*B[k][j]     */
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Lacc_scal_loop
.Lacc_done:

        incq    %r11                           /* k++                     */
        leaq    (%r10,%rsi,8), %r10            /* next row of B           */
        jmp     .Lk_loop
.Lk_done:

        leaq    (%rcx,%rsi,8), %rcx            /* next row of C           */
        leaq    (%r8,%rdx,8), %r8              /* next row of A           */
        decq    %rdi
        jne     .Lrow

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
