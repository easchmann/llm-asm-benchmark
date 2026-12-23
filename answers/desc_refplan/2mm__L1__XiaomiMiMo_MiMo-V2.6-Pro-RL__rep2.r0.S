/*
 * mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *
 *   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]          (ni x nj scratch, row-major)
 *   D[i][j]   = beta  * D[i][j] + sum_k tmp[i][k] * C[k][j]
 *
 * A: ni x nk,  B: nk x nj,  C: nj x nl,  D: ni x nl,  tmp: ni x nj
 * GNU as, AT&T syntax, System V ABI, SSE2/AVX/AVX2 only.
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

        /* stack arguments:  B at 56(%rsp), C at 64(%rsp), D at 72(%rsp) */
        movq    56(%rsp), %r10              /* B base  */
        movq    64(%rsp), %r11              /* C base  */
        movq    72(%rsp), %r12              /* D base  */

        /* ---------------- phase 1:  tmp = alpha * (A * B) ---------------- */
        xorq    %rbx, %rbx                  /* i = 0                    */
        movq    %r8,  %r13                  /* r13 -> tmp[i] (advances) */
        movq    %r9,  %r14                  /* r14 -> A[i]  (advances)  */
        movq    %rsi, %r9
        andq    $-4,  %r9                   /* r9 = (nj/4)*4            */
        vxorpd  %ymm7, %ymm7, %ymm7         /* zero                     */

.Lrow_i_1:
        /* --- clear row i of tmp (its contents are undefined) --- */
        xorq    %rax, %rax
.Lzero_vec:
        cmpq    %r9, %rax
        jge     .Lzero_vec_done
        vmovupd %ymm7, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vec
.Lzero_vec_done:
.Lzero_scal:
        cmpq    %rsi, %rax
        jge     .Lzero_scal_done
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lzero_scal
.Lzero_scal_done:

        /* --- accumulate over k --- */
        movq    %r10, %r15                  /* r15 -> B[0]              */
        xorq    %rbp, %rbp                  /* k = 0                    */
.Lk_loop:
        cmpq    %rdx, %rbp
        jge     .Lk_done

        vmovsd  (%r14,%rbp,8), %xmm6        /* A[i][k]                  */
        vmulsd  %xmm0, %xmm6, %xmm6         /* s = alpha * A[i][k]      */
        vbroadcastsd %xmm6, %ymm2           /* s broadcast over 4 lanes */

        xorq    %rax, %rax
.Lj_vec:
        cmpq    %r9, %rax
        jge     .Lj_vec_done
        vmovupd (%r15,%rax,8), %ymm4        /* B[k][j..j+3]             */
        vmovupd (%r13,%rax,8), %ymm5        /* tmp[i][j..j+3]           */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lj_vec
.Lj_vec_done:
.Lj_scal:
        cmpq    %rsi, %rax
        jge     .Lj_scal_done
        vmovsd  (%r15,%rax,8), %xmm4
        vmovsd  (%r13,%rax,8), %xmm5
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rax
        jmp     .Lj_scal
.Lj_scal_done:

        incq    %rbp
        leaq    (%r15,%rsi,8), %r15         /* next row of B            */
        jmp     .Lk_loop
.Lk_done:

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13         /* next row of tmp          */
        leaq    (%r14,%rdx,8), %r14         /* next row of A            */
        cmpq    %rdi, %rbx
        jl      .Lrow_i_1

        /* ---------------- phase 2:  D = beta*D + tmp * C ---------------- */
        vbroadcastsd %xmm1, %ymm3           /* beta broadcast           */
        xorq    %rbx, %rbx                  /* i = 0                    */
        movq    %r8,  %r13                  /* r13 -> tmp[i]            */
        movq    %r12, %r14                  /* r14 -> D[i]  (advances)  */
        movq    %rcx, %r9
        andq    $-4,  %r9                   /* r9 = (nl/4)*4            */

.Lrow_i_2:
        /* --- scale row i of D by beta --- */
        xorq    %rax, %rax
.Lscale_vec:
        cmpq    %r9, %rax
        jge     .Lscale_vec_done
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lscale_vec
.Lscale_vec_done:
.Lscale_scal:
        cmpq    %rcx, %rax
        jge     .Lscale_scal_done
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        jmp     .Lscale_scal
.Lscale_scal_done:

        /* --- accumulate over j (k of the C product) --- */
        movq    %r11, %r15                  /* r15 -> C[0]              */
        xorq    %rbp, %rbp                  /* j = 0                    */
.Lkk_loop:
        cmpq    %rsi, %rbp
        jge     .Lkk_done

        vmovsd  (%r13,%rbp,8), %xmm2        /* tmp[i][j]                */
        vbroadcastsd %xmm2, %ymm2           /* broadcast                */

        xorq    %rax, %rax
.Ll_vec:
        cmpq    %r9, %rax
        jge     .Ll_vec_done
        vmovupd (%r15,%rax,8), %ymm4        /* C[j][l..l+3]             */
        vmovupd (%r14,%rax,8), %ymm5        /* D[i][l..l+3]             */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Ll_vec
.Ll_vec_done:
.Ll_scal:
        cmpq    %rcx, %rax
        jge     .Ll_scal_done
        vmovsd  (%r15,%rax,8), %xmm4
        vmovsd  (%r14,%rax,8), %xmm5
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        incq    %rax
        jmp     .Ll_scal
.Ll_scal_done:

        incq    %rbp
        leaq    (%r15,%rcx,8), %r15         /* next row of C            */
        jmp     .Lkk_loop
.Lkk_done:

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13         /* next row of tmp          */
        leaq    (%r14,%rcx,8), %r14         /* next row of D            */
        cmpq    %rdi, %rbx
        jl      .Lrow_i_2

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
