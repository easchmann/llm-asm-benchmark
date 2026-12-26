/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * Element (i,j,k) lives at ((i*n + j)*n + k), i.e. k is the fastest
 * varying index.  For every tstep
 *
 *   B[i][j][k] = A[i][j][k] + 0.125 * (A[i-1][j][k] + A[i+1][j][k]
 *                                     + A[i][j-1][k] + A[i][j+1][k]
 *                                     + A[i][j][k-1] + A[i][j][k+1]
 *                                     - 6*A[i][j][k])
 *   A[i][j][k] = B[i][j][k] + 0.125 * ( ... same stencil on B ... )
 *
 * for 1 <= i,j,k <= n-2.  Boundary elements of A and B are never written.
 *
 * The update may be rewritten (exact real arithmetic)
 *
 *   dst = 0.25*src + 0.125*(sum of the six neighbours) = 0.125*(2*src + sum6)
 *
 * which is the form used below.  The interior of every row is computed
 * with 4-wide AVX vectors, a 2-wide SSE2 peeling step and one scalar
 * element, so all row lengths are handled exactly.
 *
 * Registers
 *   rbx          n-2      interior points per dimension
 *   r13          8*n      byte stride between neighbour rows of j
 *   r14          8*n*n    byte stride between neighbour rows of i
 *   r15          2*tsteps half steps to perform
 *   rbp          base of the source row of the current (i,j)  (k = 0)
 *   r12          base of the destination row of the current (i,j)
 *   r8..r11      source rows (i-1,j) (i+1,j) (i,j-1) (i,j+1)
 *   rdx          byte offset of k inside the row
 *   rsi,rdi      i and j loop counters
 *   ymm15        [0.125 0.125 0.125 0.125]
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdx, (%rsp)                  /* array that is read  */
        movq    %rcx, 8(%rsp)                 /* array that is written */

        movq    %rsi, %r13
        shlq    $3, %r13                      /* r13 = 8*n   (j stride) */
        movq    %rsi, %r14
        imulq   %rsi, %r14
        shlq    $3, %r14                      /* r14 = 8*n*n (i stride) */
        leaq    -2(%rsi), %rbx                /* rbx = n-2 */
        leaq    (%rdi,%rdi), %r15             /* 2 half steps per tstep */

        vmovupd .Lconst_125(%rip), %ymm15

        testq   %r15, %r15
        jz      .Ldone

        /* ---- one half step: dst = f(src) --------------------------- */
.Lphase:
        movq    (%rsp), %rax                  /* src base  */
        movq    8(%rsp), %rcx                 /* dst base  */
        movq    %rcx, (%rsp)                  /* swap roles for next half step */
        movq    %rax, 8(%rsp)

        /* rows of (i,j) = (1,1): base + i*stride_i + j*stride_j */
        movq    %rax, %rbp
        addq    %r14, %rbp
        addq    %r13, %rbp
        movq    %rcx, %r12
        addq    %r14, %r12
        addq    %r13, %r12

        movq    %rbx, %rsi                    /* i counter */
.Li_loop:
        movq    %rbx, %rdi                    /* j counter */
.Lj_loop:
        /* the six neighbour rows of the current row */
        movq    %rbp, %r8
        subq    %r14, %r8                     /* i-1 */
        movq    %rbp, %r9
        addq    %r14, %r9                     /* i+1 */
        movq    %rbp, %r10
        subq    %r13, %r10                    /* j-1 */
        movq    %rbp, %r11
        addq    %r13, %r11                    /* j+1 */

        movq    %rbx, %rcx
        shrq    $2, %rcx                      /* full 4 element chunks */
        movq    $8, %rdx                      /* offset of k = 1 */
        testq   %rcx, %rcx
        jz      .Lvec_done

        .p2align 4
.Lvec_loop:
        vmovupd -8(%rbp,%rdx,1), %ymm1        /* k-1 */
        vmovupd  8(%rbp,%rdx,1), %ymm2        /* k+1 */
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  (%r8,%rdx,1), %ymm3          /* i-1 */
        vmovupd  (%r9,%rdx,1), %ymm4          /* i+1 */
        vaddpd   %ymm4, %ymm3, %ymm3
        vaddpd   %ymm3, %ymm1, %ymm1
        vmovupd  (%r10,%rdx,1), %ymm5         /* j-1 */
        vmovupd  (%r11,%rdx,1), %ymm6         /* j+1 */
        vaddpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm1, %ymm1          /* sum6 */
        vmovupd  (%rbp,%rdx,1), %ymm0         /* centre */
        vaddpd   %ymm0, %ymm0, %ymm0          /* 2*centre */
        vaddpd   %ymm1, %ymm0, %ymm0
        vmulpd   %ymm15, %ymm0, %ymm0
        vmovupd  %ymm0, (%r12,%rdx,1)
        addq     $32, %rdx
        decq     %rcx
        jnz      .Lvec_loop

.Lvec_done:
        movq    %rbx, %rax
        andq    $3, %rax                      /* 0 .. 3 elements left */
        jz      .Lrow_done

        cmpq    $2, %rax
        jl      .Lscalar                      /* a single element */

        /* ---- two remaining elements (SSE2) ------------------------- */
        vmovupd -8(%rbp,%rdx,1), %xmm1
        vmovupd  8(%rbp,%rdx,1), %xmm2
        vaddpd   %xmm2, %xmm1, %xmm1
        vmovupd  (%r8,%rdx,1), %xmm3
        vmovupd  (%r9,%rdx,1), %xmm4
        vaddpd   %xmm4, %xmm3, %xmm3
        vaddpd   %xmm3, %xmm1, %xmm1
        vmovupd  (%r10,%rdx,1), %xmm5
        vmovupd  (%r11,%rdx,1), %xmm6
        vaddpd   %xmm6, %xmm5, %xmm5
        vaddpd   %xmm5, %xmm1, %xmm1
        vmovupd  (%rbp,%rdx,1), %xmm0
        vaddpd   %xmm0, %xmm0, %xmm0
        vaddpd   %xmm1, %xmm0, %xmm0
        vmulpd   %xmm15, %xmm0, %xmm0
        vmovupd  %xmm0, (%r12,%rdx,1)
        addq     $16, %rdx

        cmpq    $3, %rax
        jne     .Lrow_done

        /* ---- one outstanding element ------------------------------- */
.Lscalar:
        vmovsd  -8(%rbp,%rdx,1), %xmm1
        vmovsd   8(%rbp,%rdx,1), %xmm2
        vaddsd   %xmm2, %xmm1, %xmm1
        vmovsd   (%r8,%rdx,1), %xmm3
        vmovsd   (%r9,%rdx,1), %xmm4
        vaddsd   %xmm4, %xmm3, %xmm3
        vaddsd   %xmm3, %xmm1, %xmm1
        vmovsd   (%r10,%rdx,1), %xmm5
        vmovsd   (%r11,%rdx,1), %xmm6
        vaddsd   %xmm6, %xmm5, %xmm5
        vaddsd   %xmm5, %xmm1, %xmm1
        vmovsd   (%rbp,%rdx,1), %xmm0
        vaddsd   %xmm0, %xmm0, %xmm0
        vaddsd   %xmm1, %xmm0, %xmm0
        vmulsd   %xmm15, %xmm0, %xmm0
        vmovsd   %xmm0, (%r12,%rdx,1)

.Lrow_done:
        addq    %r13, %rbp                    /* next j */
        addq    %r13, %r12
        decq    %rdi
        jnz     .Lj_loop

        /* rows have advanced (n-2)*8n; advance to j=1 of the next i:
           stride_i - (n-2)*stride_j = 8n^2 - 8n(n-2) = 2*stride_j */
        leaq    (%rbp,%r13,2), %rbp
        leaq    (%r12,%r13,2), %r12
        decq    %rsi
        jnz     .Li_loop

        decq    %r15
        jnz     .Lphase

.Ldone:
        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  32
.Lconst_125:
        .double 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
