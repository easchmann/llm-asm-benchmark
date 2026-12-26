/* call-id: 168879 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * A^T * B        (computed in place)
 *
 * A is m x m, unit lower triangular, row-major.  Only entries strictly
 * below the diagonal, A[k*m + i] with k > i, are ever read; the diagonal
 * counts as 1 and all other entries are ignored.  B is m x n, row-major,
 * overwritten with the result.
 *
 * Algorithm (two passes, no temporaries):
 *   pass 1: B *= alpha
 *   pass 2: for i = 0 .. m-1 (ascending order):
 *               B[i,:] += sum_{k > i} A[k*m+i] * B[k,:]
 *           At step i the rows k > i still hold their pass-1 values
 *           (they are only rewritten when their own turn comes), so
 *               B[i,:] = alpha*B0[i,:] + sum_{k>i} A[k,i]*(alpha*B0[k,:])
 *                      = alpha * (A^T B0)[i,:]  for unit-diagonal A.
 *
 * Note: in the 16-column chunk loop the four YMM accumulators are
 * 32 bytes (= 4 doubles) apart, i.e. offsets 0/32/64/96 from the chunk
 * base; they must not overlap.
 *
 * GNU as, AT&T syntax, System V x86-64 ABI.
 * Uses only SSE2/AVX (VEX-encoded) instructions: no FMA3, no AVX-512,
 * no function calls.
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        /* args: %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B */
        push    %rbx
        push    %r12
        push    %r13
        sub     $8, %rsp
        vmovsd  %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm15      /* ymm15 = alpha in every lane */
        mov     %rdx, %r8                /* r8 = A (kept for whole call) */

/* ---------------- pass 1: scale every element of B by alpha --------- */
        mov     %rdi, %rax
        imul    %rsi, %rax               /* rax = m*n elements */
        mov     %rax, %rdx
        and     $15, %rdx                /* leftover (<16) elements */
        shr     $4, %rax                 /* full 16-element blocks */
        mov     %rcx, %r10               /* walking pointer over B */
        test    %rax, %rax
        jz      .Lp1_scalar
.Lp1_vec:
        vmulpd  (%r10), %ymm15, %ymm0
        vmulpd  32(%r10), %ymm15, %ymm1
        vmulpd  64(%r10), %ymm15, %ymm2
        vmulpd  96(%r10), %ymm15, %ymm3
        vmovupd %ymm0, (%r10)
        vmovupd %ymm1, 32(%r10)
        vmovupd %ymm2, 64(%r10)
        vmovupd %ymm3, 96(%r10)
        add     $128, %r10
        dec     %rax
        jnz     .Lp1_vec
.Lp1_scalar:
        test    %rdx, %rdx
        jz      .Lp1_done
.Lp1_tail:
        vmulsd  (%r10), %xmm15, %xmm0    /* alpha * B[j] */
        vmovsd  %xmm0, (%r10)
        add     $8, %r10
        dec     %rdx
        jnz     .Lp1_tail
.Lp1_done:
        cmp     $1, %rdi                 /* m == 1: B = alpha*B already */
        je      .Ldone

/* ---------------- pass 2: forward row updates ----------------------- */
        xor     %r9d, %r9d               /* i = 0 */
.Li_loop:
        cmp     %rdi, %r9
        jge     .Ldone

        /* r10 = &B[i][0] = B + i*n */
        mov     %r9, %rax
        imul    %rsi, %rax
        lea     (%rcx, %rax, 8), %r10

        /* r11 = &A[(i+1)*m + i]: first A entry used by row i (k = i+1) */
        mov     %r9, %rax
        imul    %rdi, %rax
        add     %rdi, %rax
        add     %r9, %rax
        lea     (%r8, %rax, 8), %r11

        xor     %ebx, %ebx               /* jj = current column index (doubles) */

/* ~~~~~ main vector loop: 16 columns per chunk, 4 accumulators ~~~~~~~~ */
/* Each ymm holds 4 doubles (32 bytes): offsets 0 / 32 / 64 / 96.        */
.Lvec:
        mov     %rsi, %rax
        sub     %rbx, %rax               /* rax = n - jj */
        cmp     $16, %rax
        jl      .Lvec4

        vmovupd (%r10, %rbx, 8), %ymm0   /* acc0 = B[i][jj..jj+3] */
        vmovupd 32(%r10, %rbx, 8), %ymm1 /* acc1 = B[i][jj+4..jj+7] */
        vmovupd 64(%r10, %rbx, 8), %ymm2 /* acc2 = B[i][jj+8..jj+11] */
        vmovupd 96(%r10, %rbx, 8), %ymm3 /* acc3 = B[i][jj+12..jj+15] */

        mov     %r11, %r12               /* &A[k][i], starting at k = i+1 */
        lea     (%r10, %rsi, 8), %r13    /* &B[i+1][0] */

        mov     %rdi, %rdx
        sub     %r9, %rdx
        dec     %rdx                     /* rdx = number of k values = m-i-1 */
        jle     .Lvec_store

.Lk_loop:
        vbroadcastsd (%r12), %ymm5       /* a = A(k, i) */
        vmulpd  (%r13, %rbx, 8), %ymm5, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  32(%r13, %rbx, 8), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  64(%r13, %rbx, 8), %ymm5, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  96(%r13, %rbx, 8), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        lea     (%r12, %rdi, 8), %r12    /* A(k,i) -> A(k+1,i): stride m */
        lea     (%r13, %rsi, 8), %r13    /* next row of B: stride n */
        dec     %rdx
        jnz     .Lk_loop

.Lvec_store:
        vmovupd %ymm0, (%r10, %rbx, 8)
        vmovupd %ymm1, 32(%r10, %rbx, 8)
        vmovupd %ymm2, 64(%r10, %rbx, 8)
        vmovupd %ymm3, 96(%r10, %rbx, 8)
        add     $16, %rbx
        jmp     .Lvec

/* ~~~~~ secondary vector loop: 4 columns per chunk, 1 accumulator ~~~~~ */
.Lvec4:
        mov     %rsi, %rax
        sub     %rbx, %rax
        cmp     $4, %rax
        jl      .Lscal

        vmovupd (%r10, %rbx, 8), %ymm0
        mov     %r11, %r12
        lea     (%r10, %rsi, 8), %r13
        mov     %rdi, %rdx
        sub     %r9, %rdx
        dec     %rdx
        jle     .Lvec4_store

.Lk4:
        vbroadcastsd (%r12), %ymm5
        vmulpd  (%r13, %rbx, 8), %ymm5, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        lea     (%r12, %rdi, 8), %r12
        lea     (%r13, %rsi, 8), %r13
        dec     %rdx
        jnz     .Lk4

.Lvec4_store:
        vmovupd %ymm0, (%r10, %rbx, 8)
        add     $4, %rbx
        jmp     .Lvec4

/* ~~~~~ scalar tail: last 0..3 columns of row i ~~~~~~~~~~~~~~~~~~~~~~~ */
.Lscal:
        cmp     %rsi, %rbx
        jge     .Lnext_i

        lea     (%r10, %rbx, 8), %rax    /* &B[i][j] */
        vmovsd  (%rax), %xmm6            /* acc = B[i][j] (already alpha-scaled) */
        mov     %r11, %r12
        lea     (%rax, %rsi, 8), %r13    /* &B[i+1][j] */
        mov     %rdi, %rdx
        sub     %r9, %rdx
        dec     %rdx
        jle     .Lscal_store

.Lk_scal:
        vmovsd  (%r12), %xmm7            /* A(k, i) */
        vmulsd  (%r13), %xmm7, %xmm7     /* A(k, i) * B[k][j] */
        vaddsd  %xmm7, %xmm6, %xmm6
        lea     (%r12, %rdi, 8), %r12
        lea     (%r13, %rsi, 8), %r13
        dec     %rdx
        jnz     .Lk_scal

.Lscal_store:
        vmovsd  %xmm6, (%rax)
        add     $1, %rbx
        jmp     .Lscal

.Lnext_i:
        inc     %r9
        jmp     .Li_loop

.Ldone:
        vzeroupper
        add     $8, %rsp
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
