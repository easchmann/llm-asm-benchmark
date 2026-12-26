/*
 * gemm.S -- C := alpha*A*B + beta*C   (row-major, double precision)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * System V AMD64:  ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1,
 *                  C=rcx, A=r8, B=r9
 *
 * Per row i of C:
 *    acc[0..nj-1] = 0
 *    for k = 0..nk-1:                       (B streamed contiguously)
 *        t = alpha * A[i][k]                (broadcast to all lanes)
 *        acc[j..j+3] += t * B[k][j..j+3]    (4-wide AVX, remainder scalar)
 *    C[i][j] = beta*C[i][j] + acc[j]
 *
 * The per-row accumulator lives in a stack buffer (ceil(nj/4)*32 bytes).
 * Only AVX (VEX, 256-bit) instructions are used; no AVX-512, no FMA,
 * no calls.
 */

        .text
        .p2align 4
        .globl gemm
        .type  gemm, @function
gemm:
        push   %rbp
        mov    %rsp, %rbp
        push   %rbx
        push   %r12
        push   %r13
        push   %r14
        push   %r15

        /* ---- move arguments into long-lived registers ---- */
        mov    %rsi, %rbx            /* rbx = nj (temporary) */
        mov    %rdx, %r12            /* r12 = nk (k counter, reloaded per row) */
        mov    %rcx, %r13            /* r13 = current row of C */
        mov    %r8,  %r14            /* r14 = current row of A */
        mov    %r9,  %r15            /* r15 = B */

        /* spill alpha/beta, then broadcast them */
        vmovsd %xmm0, -48(%rbp)
        vmovsd %xmm1, -56(%rbp)
        vbroadcastsd -48(%rbp), %ymm0   /* ymm0 = alpha in all lanes */
        vbroadcastsd -56(%rbp), %ymm1   /* ymm1 = beta  in all lanes */

        /* ---- derived constants ---- */
        mov    %rbx, %r10
        shl    $3, %r10              /* r10 = 8*nj : row stride of B and C */
        mov    %r12, %r11
        shl    $3, %r11              /* r11 = 8*nk : row stride of A */

        mov    %rbx, %rsi
        and    $3, %rsi              /* rsi = nj % 4  (scalar tail width) */
        mov    %rbx, %r9
        shr    $2, %r9
        shl    $5, %r9               /* r9  = 32*(nj/4): bytes of full 4-blocks */

        /* stack buffer: r9 bytes (+32 when nj%4 != 0), plus 40 for slots */
        mov    %r9, %rax
        test   %rsi, %rsi
        jz     .Lszdone
        add    $32, %rax
.Lszdone:
        add    $40, %rax
        sub    %rax, %rsp

.Lrow:                               /* ---------- one row of C ---------- */
        /* zero the accumulator buffer: r9 bytes, +32 when nj%4 != 0 */
        mov    %r9, %rbx
        test   %rsi, %rsi
        jz     .Lzb
        add    $32, %rbx
.Lzb:
        vxorpd %ymm4, %ymm4, %ymm4
        xor    %ecx, %ecx
.Lzloop:
        vmovupd %ymm4, (%rsp,%rcx)
        add    $32, %rcx
        cmp    %rbx, %rcx
        jl     .Lzloop

        /* k-loop: acc += (alpha*A[i][k]) * B[k][:] */
        mov    %r15, %rax            /* rax = current row of B */
        mov    %r14, %rdx            /* rdx = current element of the A row */
        mov    %r11, %r12
        shr    $3, %r12              /* r12 = nk */
.Lk:
        vbroadcastsd (%rdx), %ymm2
        vmulpd %ymm0, %ymm2, %ymm2   /* ymm2 = alpha*A[i][k] in all lanes */
        add    $8, %rdx

        xor    %ecx, %ecx
        lea    -64(%r9), %rbx        /* rbx = r9-64 : pair-loop bound */
        cmp    %rbx, %rcx
        jg     .Ljs
.Ljp:                                /* two 4-double blocks at a time */
        vmulpd  (%rax,%rcx),   %ymm2, %ymm3
        vmulpd  32(%rax,%rcx), %ymm2, %ymm6
        vmovupd (%rsp,%rcx),   %ymm4
        vmovupd 32(%rsp,%rcx), %ymm5
        vaddpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm4, (%rsp,%rcx)
        vmovupd %ymm5, 32(%rsp,%rcx)
        add     $64, %rcx
        cmp     %rbx, %rcx
        jle     .Ljp
.Ljs:                                /* remaining single 4-double blocks */
        cmp    %r9, %rcx
        jge    .Ljdone
.Ljsb:
        vmulpd  (%rax,%rcx), %ymm2, %ymm3
        vmovupd (%rsp,%rcx), %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rsp,%rcx)
        add     $32, %rcx
        cmp     %r9, %rcx
        jl      .Ljsb
.Ljdone:
        /* scalar tail columns (nj%4 of them) */
        test   %rsi, %rsi
        jz     .Lntail
        mov    %rsi, %rbx
.Lktail:
        vmulsd (%rax,%rcx), %xmm2, %xmm3  /* (low lane of ymm2)*B[k][j] */
        vmovsd (%rsp,%rcx), %xmm4
        vaddsd %xmm3, %xmm4, %xmm4
        vmovsd %xmm4, (%rsp,%rcx)
        add    $8, %rcx
        dec    %rbx
        jnz    .Lktail
.Lntail:
        add    %r10, %rax            /* advance to next row of B */
        dec    %r12
        jnz    .Lk

        /* C[i][j] = beta*C[i][j] + acc[j] */
        xor    %ecx, %ecx
        test   %r9, %r9
        jz     .Lcsc
.Lcblk:
        vmulpd  (%r13,%rcx), %ymm1, %ymm3
        vmovupd (%rsp,%rcx), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r13,%rcx)
        add     $32, %rcx
        cmp     %r9, %rcx
        jl      .Lcblk
.Lcsc:                               /* scalar tail (rcx == r9 here) */
        test   %rsi, %rsi
        jz     .Lcrow
        mov    %rsi, %rbx
.Lctail:
        vmovsd (%r13,%rcx), %xmm3
        vmulsd %xmm1, %xmm3, %xmm3
        vmovsd (%rsp,%rcx), %xmm4
        vaddsd %xmm4, %xmm3, %xmm3
        vmovsd %xmm3, (%r13,%rcx)
        add    $8, %rcx
        dec    %rbx
        jnz    .Lctail
.Lcrow:
        add    %r10, %r13            /* next row of C */
        add    %r11, %r14            /* next row of A */
        dec    %rdi
        jnz    .Lrow

        vzeroupper
        lea    -40(%rbp), %rsp
        pop    %r15
        pop    %r14
        pop    %r13
        pop    %r12
        pop    %rbx
        pop    %rbp
        ret

        .size gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
