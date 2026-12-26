/* mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
       double *tmp, const double *A, const double *B, const double *C, double *D)

   Computes:
       tmp = alpha * (A x B)                 (A: ni x nk, B: nk x nj)
       D   = beta * D + tmp x C              (C: nj x nl, D: ni x nl)
   All matrices row-major:
       element (i,j) of a c-column matrix is at index i*c + j.

   GNU assembler, AT&T syntax, x86-64 System V ABI.  Leaf function.
   Uses AVX/AVX2 (including FMA); no AVX-512; no calls.

   Register map (callee-saved values live across both kernels):
     r12 = ni   rbx = nj   rbp = nk   r13 = nl   r14 = tmp
     r15 = A (kernel 1) / D (kernel 2)
     ymm14 = beta   ymm15 = alpha
     r8/r9/r10/r11/rax/rcx/rdx/rsi/rdi are scratch.
   Stack arguments after prologue (6 pushes + sub 8):
     B at 64(%rsp), C at 72(%rsp), D at 80(%rsp)

   Strategy: for each kernel, the block of 16 columns of the second
   matrix is the outer loop, rows of the first matrix are the middle
   loop and the contracted dimension is the inner loop, so the
   16-column slice stays cache resident while all output rows are
   produced.  Column remainders are done in 4-wide and scalar pieces.
*/

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp

        movq    %rdi, %r12              /* ni */
        movq    %rsi, %rbx              /* nj */
        movq    %rdx, %rbp              /* nk */
        movq    %rcx, %r13              /* nl */
        movq    %r8,  %r14              /* tmp base */
        movq    %r9,  %r15              /* A base */
        vbroadcastsd %xmm0, %ymm15      /* alpha in all lanes */
        vbroadcastsd %xmm1, %ymm14      /* beta  in all lanes */

/* ================= kernel 1:  tmp = alpha * (A x B) ================= */

        movq    64(%rsp), %r8           /* B base */
        movq    %rbx, %rcx              /* remaining columns = nj */
        xorq    %r11, %r11              /* byte offset of current column block */

.Lk1w16:
        cmpq    $16, %rcx
        jb      .Lk1w4
        movq    %r12, %rdi              /* i = ni */
        movq    %r14, %r9               /* tmp row pointer */
        movq    %r15, %r10              /* A row pointer */
.Lk1w16_i:
        vxorpd  %xmm0, %xmm0, %xmm0     /* zero 4 accumulators */
        vmovapd %xmm0, %xmm1
        vmovapd %xmm0, %xmm2
        vmovapd %xmm0, %xmm3
        leaq    (%r8,%r11), %rax        /* first row of B slice */
        movq    %r10, %rdx
        movq    %rbp, %rsi              /* k = nk */
        .p2align 4
.Lk1w16_k:
        vbroadcastsd (%rdx), %ymm12     /* a = A[i][k] */
        vfmadd231pd (%rax), %ymm12, %ymm0
        vfmadd231pd 32(%rax), %ymm12, %ymm1
        vfmadd231pd 64(%rax), %ymm12, %ymm2
        vfmadd231pd 96(%rax), %ymm12, %ymm3
        addq    $8, %rdx
        leaq    (%rax,%rbx,8), %rax     /* next B row (+nj*8) */
        decq    %rsi
        jnz     .Lk1w16_k
        vmulpd  %ymm15, %ymm0, %ymm0    /* scale result by alpha */
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%r9,%r11)
        vmovupd %ymm1, 32(%r9,%r11)
        vmovupd %ymm2, 64(%r9,%r11)
        vmovupd %ymm3, 96(%r9,%r11)
        leaq    (%r9,%rbx,8), %r9       /* next tmp row (+nj*8) */
        leaq    (%r10,%rbp,8), %r10     /* next A row (+nk*8) */
        decq    %rdi
        jnz     .Lk1w16_i
        addq    $128, %r11
        subq    $16, %rcx
        jmp     .Lk1w16

.Lk1w4:
        cmpq    $4, %rcx
        jb      .Lk1w1
        movq    %r12, %rdi
        movq    %r14, %r9
        movq    %r15, %r10
.Lk1w4_i:
        vxorpd  %xmm0, %xmm0, %xmm0
        leaq    (%r8,%r11), %rax
        movq    %r10, %rdx
        movq    %rbp, %rsi
        .p2align 4
.Lk1w4_k:
        vbroadcastsd (%rdx), %ymm12
        vfmadd231pd (%rax), %ymm12, %ymm0
        addq    $8, %rdx
        leaq    (%rax,%rbx,8), %rax
        decq    %rsi
        jnz     .Lk1w4_k
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%r11)
        leaq    (%r9,%rbx,8), %r9
        leaq    (%r10,%rbp,8), %r10
        decq    %rdi
        jnz     .Lk1w4_i
        addq    $32, %r11
        subq    $4, %rcx
        jmp     .Lk1w16

.Lk1w1:
        testq   %rcx, %rcx
        jz      .Lk1done
        movq    %r12, %rdi
        movq    %r14, %r9
        movq    %r15, %r10
.Lk1w1_i:
        vxorpd  %xmm0, %xmm0, %xmm0
        leaq    (%r8,%r11), %rax
        movq    %r10, %rdx
        movq    %rbp, %rsi
        .p2align 4
.Lk1w1_k:
        vmovsd  (%rdx), %xmm4           /* a = A[i][k] */
        vmovsd  (%rax), %xmm5           /* b = B[k][j] */
        vfmadd231sd %xmm5, %xmm4, %xmm0
        addq    $8, %rdx
        leaq    (%rax,%rbx,8), %rax
        decq    %rsi
        jnz     .Lk1w1_k
        vmulsd  %xmm15, %xmm0, %xmm0    /* scale by alpha */
        vmovsd  %xmm0, (%r9,%r11)
        leaq    (%r9,%rbx,8), %r9
        leaq    (%r10,%rbp,8), %r10
        decq    %rdi
        jnz     .Lk1w1_i
        addq    $8, %r11
        decq    %rcx
        jmp     .Lk1w16

.Lk1done:

/* ============ kernel 2:  D = beta * D + (tmp x C) ============ */

        movq    72(%rsp), %r8           /* C base */
        movq    80(%rsp), %r15          /* D base */
        movq    %r13, %rcx              /* remaining columns = nl */
        xorq    %r11, %r11              /* byte offset of current column block */

.Lk2w16:
        cmpq    $16, %rcx
        jb      .Lk2w4
        movq    %r12, %rdi              /* i = ni */
        movq    %r14, %r9               /* tmp row pointer */
        movq    %r15, %r10              /* D row pointer */
.Lk2w16_i:
        vxorpd  %xmm0, %xmm0, %xmm0     /* zero 4 accumulators */
        vmovapd %xmm0, %xmm1
        vmovapd %xmm0, %xmm2
        vmovapd %xmm0, %xmm3
        movq    %r9, %rdx               /* advances tmp column per j */
        leaq    (%r8,%r11), %rax        /* first row of C slice */
        movq    %rbx, %rsi              /* j = nj */
        .p2align 4
.Lk2w16_j:
        vbroadcastsd (%rdx), %ymm12     /* t = tmp[i][j] */
        vfmadd231pd (%rax), %ymm12, %ymm0
        vfmadd231pd 32(%rax), %ymm12, %ymm1
        vfmadd231pd 64(%rax), %ymm12, %ymm2
        vfmadd231pd 96(%rax), %ymm12, %ymm3
        addq    $8, %rdx
        leaq    (%rax,%r13,8), %rax     /* next C row (+nl*8) */
        decq    %rsi
        jnz     .Lk2w16_j
        vmovupd (%r10,%r11), %ymm13
        vfmadd231pd %ymm14, %ymm13, %ymm0  /* beta*D + acc */
        vmovupd %ymm0, (%r10,%r11)
        vmovupd 32(%r10,%r11), %ymm13
        vfmadd231pd %ymm14, %ymm13, %ymm1
        vmovupd %ymm1, 32(%r10,%r11)
        vmovupd 64(%r10,%r11), %ymm13
        vfmadd231pd %ymm14, %ymm13, %ymm2
        vmovupd %ymm2, 64(%r10,%r11)
        vmovupd 96(%r10,%r11), %ymm13
        vfmadd231pd %ymm14, %ymm13, %ymm3
        vmovupd %ymm3, 96(%r10,%r11)
        leaq    (%r9,%rbx,8), %r9       /* next tmp row (+nj*8) */
        leaq    (%r10,%r13,8), %r10     /* next D row (+nl*8) */
        decq    %rdi
        jnz     .Lk2w16_i
        addq    $128, %r11
        subq    $16, %rcx
        jmp     .Lk2w16

.Lk2w4:
        cmpq    $4, %rcx
        jb      .Lk2w1
        movq    %r12, %rdi
        movq    %r14, %r9
        movq    %r15, %r10
.Lk2w4_i:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r9, %rdx
        leaq    (%r8,%r11), %rax
        movq    %rbx, %rsi
        .p2align 4
.Lk2w4_j:
        vbroadcastsd (%rdx), %ymm12
        vfmadd231pd (%rax), %ymm12, %ymm0
        addq    $8, %rdx
        leaq    (%rax,%r13,8), %rax
        decq    %rsi
        jnz     .Lk2w4_j
        vmovupd (%r10,%r11), %ymm13
        vfmadd231pd %ymm14, %ymm13, %ymm0
        vmovupd %ymm0, (%r10,%r11)
        leaq    (%r9,%rbx,8), %r9
        leaq    (%r10,%r13,8), %r10
        decq    %rdi
        jnz     .Lk2w4_i
        addq    $32, %r11
        subq    $4, %rcx
        jmp     .Lk2w16

.Lk2w1:
        testq   %rcx, %rcx
        jz      .Lk2done
        movq    %r12, %rdi
        movq    %r14, %r9
        movq    %r15, %r10
.Lk2w1_i:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r9, %rdx
        leaq    (%r8,%r11), %rax
        movq    %rbx, %rsi
        .p2align 4
.Lk2w1_j:
        vmovsd  (%rdx), %xmm4           /* t = tmp[i][j] */
        vmovsd  (%rax), %xmm5           /* c = C[j][l] */
        vfmadd231sd %xmm5, %xmm4, %xmm0
        addq    $8, %rdx
        leaq    (%rax,%r13,8), %rax
        decq    %rsi
        jnz     .Lk2w1_j
        vmovsd  (%r10,%r11), %xmm6      /* d = D[i][l] */
        vfmadd231sd %xmm14, %xmm6, %xmm0  /* acc + d*beta */
        vmovsd  %xmm0, (%r10,%r11)
        leaq    (%r9,%rbx,8), %r9
        leaq    (%r10,%r13,8), %r10
        decq    %rdi
        jnz     .Lk2w1_i
        addq    $8, %r11
        decq    %rcx
        jmp     .Lk2w16

.Lk2done:
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
