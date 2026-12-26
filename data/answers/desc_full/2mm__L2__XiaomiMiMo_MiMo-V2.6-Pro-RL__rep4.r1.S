/*
 * mm2  --  D = alpha * A * B * C + beta * D
 *
 *   A   : ni x nk   B : nk x nj   C : nj x nl   D : ni x nl   tmp : ni x nj
 *   All matrices are row-major: element (i,j) of a matrix with c columns
 *   lives at index i*c + j.  D is read and written (updated from its input
 *   values).  tmp is scratch only.  No two arrays overlap.
 *
 * Algorithm
 *   1)  tmp = A * B
 *         for i:  tmp[i,:]  = 0
 *                 for k:  tmp[i,:] += A[i,k] * B[k,:]
 *   2)  D = beta * D + (alpha * tmp) * C
 *         for i:  D[i,:]   = beta * D[i,:]
 *                 for j:  D[i,:]   += (alpha * tmp[i,j]) * C[j,:]
 *
 *   alpha is applied when tmp[i,j] is consumed; mathematically identical to
 *   scaling tmp (= alpha*A*B) first.
 *
 * System V AMD64 ABI (Linux):
 *   rdi = ni   rsi = nj   rdx = nk   rcx = nl
 *   xmm0 = alpha   xmm1 = beta
 *   r8 = tmp   r9 = A
 *   stack at entry : 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
 *   -> after the prologue : 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
 *
 * Only SSE2/AVX/AVX2 instructions are used.  No external calls.
 */

        .text
        .p2align 4,,15
        .globl  mm2
        .type   mm2, @function
mm2:
        .cfi_startproc
        pushq   %rbp
        .cfi_def_cfa_offset 16
        .cfi_offset %rbp, -16
        movq    %rsp, %rbp
        .cfi_def_cfa_register %rbp
        pushq   %rbx
        .cfi_offset %rbx, -24
        pushq   %r12
        .cfi_offset %r12, -32
        pushq   %r13
        .cfi_offset %r13, -40
        pushq   %r14
        .cfi_offset %r14, -48
        pushq   %r15
        .cfi_offset %r15, -56

        /* ---- keep the arguments in callee-used registers ---- */
        movq    %rdi, %r15              /* ni                */
        movq    %rsi, %rbx              /* nj                */
        movq    %rdx, %r13              /* nk                */
        movq    %rcx, %r14              /* nl                */
        movq    %r8,  %r10              /* tmp base (kept)   */
        movq    %r9,  %rdi              /* A running pointer */
        vmovapd %xmm0, %xmm15           /* alpha             */
        vmovapd %xmm1, %xmm14           /* beta              */

/* =====================================================================
 *  Phase 1 :  tmp = A * B                 (ni x nk  *  nk x nj)
 * ===================================================================== */
        movq    16(%rbp), %r11          /* B base                        */
        movq    %r10,     %rsi          /* tmp[i,0] row pointer          */
        movq    %r15,     %r12          /* i counter = ni                */
        vxorpd  %ymm4, %ymm4, %ymm4     /* zero constant                 */

        .p2align 4
.Li1:
        /* ---- tmp[i,:] = 0 ---- */
        movq    %rsi, %rax
        movq    %rbx, %rcx              /* nj elements                   */
        cmpq    $4, %rcx
        jl      .Lz1_tail
        .p2align 4,,10
.Lz1_vec:
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lz1_vec
.Lz1_tail:
        testq   %rcx, %rcx
        jle     .Lz1_done
.Lz1_s:
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax
        subq    $1, %rcx
        jg      .Lz1_s
.Lz1_done:

        /* ---- for k = 0..nk-1 : tmp[i,:] += A[i,k] * B[k,:] ---- */
        movq    %r13, %rdx              /* k counter = nk                */
        movq    %r11, %r8               /* B[k,0] pointer (reset per i)  */
        .p2align 4,,10
.Lk1:
        vbroadcastsd (%rdi), %ymm0      /* a = A[i,k] broadcast          */

        movq    %rsi, %rax              /* tmp row pointer               */
        movq    %rbx, %rcx              /* nj elements                   */
        cmpq    $4, %rcx
        jl      .Lj1_tail
        .p2align 4,,10
.Lj1_vec:
        vmovupd (%r8),  %ymm3           /* B[k,j : j+3]                  */
        vmulpd  %ymm0,  %ymm3, %ymm3    /* a * B                         */
        vmovupd (%rax), %ymm2           /* tmp[i,j : j+3]                */
        vaddpd  %ymm2,  %ymm3, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        addq    $32, %r8
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lj1_vec
.Lj1_tail:
        cmpq    $2, %rcx
        jl      .Lj1_s
        vmovupd (%r8),  %xmm3
        vmulpd  %xmm0,  %xmm3, %xmm3
        vmovupd (%rax), %xmm2
        vaddpd  %xmm2,  %xmm3, %xmm2
        vmovupd %xmm2,  (%rax)
        addq    $16, %rax
        addq    $16, %r8
        subq    $2, %rcx
.Lj1_s:
        testq   %rcx, %rcx
        jle     .Lj1_done
.Lj1_s1:
        vmovsd  (%r8),  %xmm3
        vmulsd  %xmm0,  %xmm3, %xmm3
        vmovsd  (%rax), %xmm2
        vaddsd  %xmm2,  %xmm3, %xmm2
        vmovsd  %xmm2,  (%rax)
        addq    $8, %rax
        addq    $8, %r8
        subq    $1, %rcx
        jg      .Lj1_s1
.Lj1_done:
        /* r8 advanced by exactly nj elements -> B row consumed          */
        addq    $8, %rdi                /* next A[i,k]                   */
        subq    $1, %rdx
        jg      .Lk1

        leaq    (%rsi,%rbx,8), %rsi     /* next tmp row                  */
        subq    $1, %r12
        jg      .Li1

/* =====================================================================
 *  Phase 2 :  D = beta*D + (alpha*tmp) * C
 * ===================================================================== */
        vbroadcastsd %xmm14, %ymm7      /* beta in all lanes             */
        movq    32(%rbp), %rsi          /* D[i,0] row pointer            */
        movq    24(%rbp), %r11          /* C base                        */
        movq    %r10,     %rdi          /* tmp[i,0] row base  <-- fix    */
        movq    %r15,     %r12          /* i counter = ni                */

        .p2align 4
.Li2:
        /* ---- D[i,:] *= beta ---- */
        movq    %rsi, %rax
        movq    %r14, %r9               /* nl elements                   */
        cmpq    $4, %r9
        jl      .Lb2_tail
        .p2align 4,,10
.Lb2_vec:
        vmovupd (%rax), %ymm2
        vmulpd  %ymm7,  %ymm2, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        subq    $4, %r9
        cmpq    $4, %r9
        jge     .Lb2_vec
.Lb2_tail:
        cmpq    $2, %r9
        jl      .Lb2_s
        vmovupd (%rax), %xmm2
        vmulpd  %xmm7,  %xmm2, %xmm2
        vmovupd %xmm2,  (%rax)
        addq    $16, %rax
        subq    $2, %r9
.Lb2_s:
        testq   %r9, %r9
        jle     .Lb2_done
.Lb2_s1:
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm7,  %xmm2, %xmm2
        vmovsd  %xmm2,  (%rax)
        addq    $8, %rax
        subq    $1, %r9
        jg      .Lb2_s1
.Lb2_done:

        /* ---- for j = 0..nj-1 : D[i,:] += (alpha*tmp[i,j]) * C[j,:] ---- */
        movq    %r11, %rdx              /* C[j,0] pointer (reset per i)  */
        movq    %rdi, %r8               /* tmp[i,j] running ptr  <-- fix */
        movq    %rbx, %rcx              /* j counter = nj                */
        .p2align 4,,10
.Lj2:
        vmovsd  (%r8), %xmm0            /* tmp[i,j]                      */
        vmulsd  %xmm15, %xmm0, %xmm0    /* * alpha                       */
        vbroadcastsd %xmm0, %ymm0

        movq    %rsi, %rax              /* D row pointer                 */
        movq    %r14, %r9               /* nl elements                   */
        cmpq    $4, %r9
        jl      .Lc2_tail
        .p2align 4,,10
.Lc2_vec:
        vmovupd (%rdx), %ymm3           /* C[j,l : l+3]                  */
        vmulpd  %ymm0,  %ymm3, %ymm3
        vmovupd (%rax), %ymm2           /* D[i,l : l+3]                  */
        vaddpd  %ymm2,  %ymm3, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        addq    $32, %rdx
        subq    $4, %r9
        cmpq    $4, %r9
        jge     .Lc2_vec
.Lc2_tail:
        cmpq    $2, %r9
        jl      .Lc2_s
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm0,  %xmm3, %xmm3
        vmovupd (%rax), %xmm2
        vaddpd  %ymm2,  %ymm3, %ymm2
        vmovupd %xmm2,  (%rax)
        addq    $16, %rax
        addq    $16, %rdx
        subq    $2, %r9
.Lc2_s:
        testq   %r9, %r9
        jle     .Lc2_done
.Lc2_s1:
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm0,  %xmm3, %xmm3
        vmovsd  (%rax), %xmm2
        vaddsd  %ymm2,  %xmm3, %xmm2
        vmovsd  %xmm2,  (%rax)
        addq    $8, %rax
        addq    $8, %rdx
        subq    $1, %r9
        jg      .Lc2_s1
.Lc2_done:
        /* rdx advanced by exactly nl -> next C row                      */
        addq    $8, %r8                 /* next tmp[i,j]                 */
        subq    $1, %rcx
        jg      .Lj2

        leaq    (%rsi,%r14,8), %rsi     /* next D row                    */
        leaq    (%rdi,%rbx,8), %rdi     /* next tmp row                  */
        subq    $1, %r12
        jg      .Li2

        /* ---- return ---- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .cfi_endproc
        .size   mm2, .-mm2

        .section        .note.GNU-stack,"",@progbits
