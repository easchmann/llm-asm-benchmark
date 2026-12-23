/*
 * trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * A^T * B
 *
 * A is m x m unit lower triangular, row-major (element (k,i) at k*m+i).
 * Only the strictly-lower part (k > i) of A is read; the diagonal is
 * implicitly 1 and the upper part is never touched (may be garbage,
 * even NaN).  B is m x n row-major, in-place.
 *
 * Rewritten row-wise:
 *   row_i(out) = alpha * ( B(i,:) + sum_{k>i} A(k,i)*B(k,:) )
 * Rows are processed top-down, so every source row k>=i is still the
 * original data when row i is produced (only rows < i are overwritten).
 * For each output row we accumulate 16 doubles at a time in 4 AVX
 * accumulators; the k-loop strides through the rows of B and broadcasts
 * the single scalar A(k,i).  The last 1..3 columns of each row (when
 * n is not a multiple of 4) are handled with masked AVX loads/stores so
 * nothing outside B(i, 0..n-1) is ever read or written (this also keeps
 * the store from clobbering the beginning of the next row).
 *
 * ABI: m -> rdi, n -> rsi, alpha -> xmm0, A -> rdx, B -> rcx.
 * Leaf function, no calls, no AVX-512 (AVX/AVX2/SSE2 only).
 */
    .text
    .globl trmm
    .type  trmm, @function
    .p2align 4
trmm:
    /* save callee-saved GPRs */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha broadcast (constant) */

    movq %rcx, %rbx                 /* rbx = base pointer of row i of B   */
    movq %rdx, %rbp                 /* rbp = A + i*(m+1) = &A(i,i)        */
    movq %rdi, %r10                 /* r10 = m - i (rows left incl. cur)  */

    /* split n: c16 chunks of 16 columns, c4 full 4-blocks, c1 leftovers */
    movq %rsi, %rax
    shrq $4, %rax
    movq %rax, %r15                 /* r15 = n/16  (constant) */
    movq %rsi, %rax
    shrq $2, %rax
    andl $3, %eax
    movl %eax, %r13d                /* r13 = (n/4)&3 full 4-blocks (const) */
    movl %esi, %eax
    andl $3, %eax
    movl %eax, %r8d                 /* r8  = n & 3 leftover columns (const) */

    testq %r10, %r10
    jz .Ldone

.Li_loop:
    movq %rbx, %r9                  /* r9 = column cursor inside row i */

    /* ------------------ chunks of 16 columns ------------------ */
    testq %r15, %r15
    jz .Lno16
    movq %r15, %rax                 /* chunk counter */
.L16_chunk:
    /* accumulators start with the unit-diagonal term B(i, cc..cc+15) */
    vmovups (%r9), %ymm0
    vmovups 32(%r9), %ymm1
    vmovups 64(%r9), %ymm2
    vmovups 96(%r9), %ymm3

    lea (%rbp,%rdi,8), %r11         /* r11 = &A(i+1, i)          */
    lea (%r9,%rsi,8), %r12          /* r12 = &B(i+1, cc)         */
    movq %r10, %r14
    decq %r14                       /* r14 = len = m-1-i rows below */
    testq %r14, %r14
    jz .L16_scale
.L16_k:
    vbroadcastsd (%r11), %ymm4      /* a = A(k, i) */
    vmulpd (%r12), %ymm4, %ymm5
    vmulpd 32(%r12), %ymm4, %ymm6
    vmulpd 64(%r12), %ymm4, %ymm7
    vmulpd 96(%r12), %ymm4, %ymm8
    vaddpd %ymm5, %ymm0, %ymm0
    vaddpd %ymm6, %ymm1, %ymm1
    vaddpd %ymm7, %ymm2, %ymm2
    vaddpd %ymm8, %ymm3, %ymm3
    lea (%r11,%rdi,8), %r11         /* next A:  += 8*m */
    lea (%r12,%rsi,8), %r12         /* next B row: += 8*n */
    decq %r14
    jnz .L16_k
.L16_scale:
    vmulpd %ymm15, %ymm0, %ymm0     /* * alpha */
    vmulpd %ymm15, %ymm1, %ymm1
    vmulpd %ymm15, %ymm2, %ymm2
    vmulpd %ymm15, %ymm3, %ymm3
    vmovups %ymm0, (%r9)
    vmovups %ymm1, 32(%r9)
    vmovups %ymm2, 64(%r9)
    vmovups %ymm3, 96(%r9)
    addq $128, %r9
    decq %rax
    jnz .L16_chunk
.Lno16:

    /* ------------------ full 4-column blocks ------------------ */
    testq %r13, %r13
    jz .Lno4
    movq %r13, %rax                 /* block counter */
.L4_block:
    vmovups (%r9), %ymm0
    lea (%rbp,%rdi,8), %r11
    lea (%r9,%rsi,8), %r12
    movq %r10, %r14
    decq %r14
    testq %r14, %r14
    jz .L4_scale
.L4_k:
    vbroadcastsd (%r11), %ymm4
    vmulpd (%r12), %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    lea (%r11,%rdi,8), %r11
    lea (%r12,%rsi,8), %r12
    decq %r14
    jnz .L4_k
.L4_scale:
    vmulpd %ymm15, %ymm0, %ymm0
    vmovups %ymm0, (%r9)
    addq $32, %r9
    decq %rax
    jnz .L4_block
.Lno4:

    /* -------- leftover 1..3 columns: masked load/store -------- */
    testq %r8, %r8
    jz .Lno1
    lea .Lmasktab(%rip), %rcx
    movl %r8d, %eax
    decl %eax
    shlq $5, %rax                   /* (c1-1)*32 byte offset into table */
    vmovdqa (%rcx,%rax), %ymm14     /* lane mask: first c1 qwords = -1  */

    vmaskmovpd (%r9), %ymm14, %ymm9 /* acc = B(i, tail); masked-off = 0 */
    lea (%rbp,%rdi,8), %r11
    lea (%r9,%rsi,8), %r12
    movq %r10, %r14
    decq %r14
    testq %r14, %r14
    jz .L1_scale
.L1_k:
    vbroadcastsd (%r11), %ymm4
    vmaskmovpd (%r12), %ymm14, %ymm10   /* masked: no OOB read */
    vmulpd %ymm4, %ymm10, %ymm10
    vaddpd %ymm10, %ymm9, %ymm9
    lea (%r11,%rdi,8), %r11
    lea (%r12,%rsi,8), %r12
    decq %r14
    jnz .L1_k
.L1_scale:
    vmulpd %ymm15, %ymm9, %ymm9
    vmaskmovpd %ymm9, %ymm14, (%r9) /* writes only the c1 valid lanes */
.Lno1:

    /* advance to next output row */
    lea (%rbx,%rsi,8), %rbx         /* rbx += 8*n */
    lea 8(%rbp,%rdi,8), %rbp        /* rbp += 8*(m+1) */
    decq %r10
    jnz .Li_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    /* .size must appear while 'trmm' and '.' are in the same section,
       otherwise (.-trmm) is a cross-section difference and not constant. */
    .size trmm, .-trmm

    /* per-lane masks for vmaskmovpd: lane enabled iff qword MSB set.
       A disabled lane merges as 0.0 on loads and is not touched on stores. */
    .section .rodata
    .p2align 5
.Lmasktab:
    .quad -1,  0,  0,  0            /* 1 leftover column  */
    .quad -1, -1,  0,  0            /* 2 leftover columns */
    .quad -1, -1, -1,  0            /* 3 leftover columns */

    .section .note.GNU-stack,"",@progbits
