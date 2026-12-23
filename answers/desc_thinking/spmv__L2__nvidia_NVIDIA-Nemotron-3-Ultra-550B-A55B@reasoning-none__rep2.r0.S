/*
 * Sparse Matrix-Vector Multiplication (SpMV) in CSR format.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI calling convention:
 *   RDI = nrows
 *   RSI = ncols
 *   RDX = rowptr
 *   RCX = col
 *   R8  = val
 *   R9  = x
 *   Stack[8] = y
 */

    .text
    .globl  spmv
    .type   spmv, @function
    .align  16
spmv:
    /* Prologue: save callee-saved registers used in the loop */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved registers for stable access */
    movq    %rdi, %r12          /* r12 = nrows */
    movq    %rdx, %r13          /* r13 = rowptr */
    movq    %rcx, %r14          /* r14 = col */
    movq    %r8,  %r15          /* r15 = val */
    movq    %r9,  %rbp          /* rbp = x (base pointer for column indexing) */
    movq    48(%rsp), %rbx      /* rbx = y (6 pushes * 8 = 48 bytes offset) */

    /* Test for zero rows */
    testq   %r12, %r12
    je      .L_done

    xorq    %rax, %rax          /* rax = row index i = 0 */

.L_outer_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r13,%rax,8), %rsi     /* rsi = rowptr[i] (start index) */
    movq    8(%r13,%rax,8), %rdi    /* rdi = rowptr[i+1] (end index) */

    /* Initialize sum for this row */
    xorpd   %xmm0, %xmm0            /* xmm0 = sum = 0.0 */

    /* Calculate iteration count */
    subq    %rsi, %rdi              /* rdi = nnz = end - start */
    je      .L_store_result         /* If nnz == 0, skip inner loop */

    /* Align val pointer (r15) for 32-byte (AVX) loads.
       val is 8-byte aligned. We need 32-byte alignment.
       misalignment = (val + start*8) % 32 = (val%32 + (start%4)*8) % 32.
       Since val%32 is 0, 8, 16, or 24.
       If val%32 == 0: aligned when start%4 == 0.
       If val%32 == 8: aligned when start%4 == 3.
       If val%32 == 16: aligned when start%4 == 2.
       If val%32 == 24: aligned when start%4 == 1.
    */
    leaq    (%r15,%rsi,8), %rdx     /* rdx = &val[start] (current val pointer) */
    movq    %r15, %rcx              /* rcx = val base */
    andq    $31, %rcx               /* rcx = val_base % 32 */
    shrq    $3, %rcx                /* rcx = (val_base % 32) / 8  (0, 1, 2, or 3) */
    movq    %rsi, %r8               /* r8 = start index */
    andq    $3, %r8                 /* r8 = start % 4 */
    addq    %rcx, %r8               /* r8 = offset_needed */
    andq    $3, %r8                 /* r8 = (start%4 + val_offset)%4. This is iterations to align. */

    /* Process scalar elements until val pointer is 32-byte aligned or nnz exhausted */
    cmpq    %rdi, %r8               /* Compare align_count (r8) with nnz (rdi) */
    cmova   %rdi, %r8               /* r8 = min(align_count, nnz) */
    testq   %r8, %r8
    je      .L_vector_loop_entry

.L_scalar_align_loop:
    vmovsd  (%rdx), %xmm1           /* Load val */
    movq    (%r14,%rsi,8), %rcx     /* Load col[index] */
    vmovsd  (%rbp,%rcx,8), %xmm2    /* Load x[col] */
    vmulsd  %xmm2, %xmm1, %xmm1     /* val * x */
    vaddsd  %xmm1, %xmm0, %xmm0     /* sum += ... */
    addq    $8, %rdx                /* val++ */
    incq    %rsi                    /* index++ */
    decq    %r8
    jne     .L_scalar_align_loop

    /* Update remaining nnz */
    subq    %r8, %rdi               /* rdi = nnz - align_count */
    je      .L_store_result

.L_vector_loop_entry:
    /* Vectorized loop: process 4 doubles (256-bit) per iteration */
    /* rdi = remaining nnz */
    movq    %rdi, %rcx
    shrq    $2, %rcx                /* rcx = nnz / 4 (vector iterations) */
    testq   %rcx, %rcx
    je      .L_scalar_cleanup

    /* Pre-load x base (rbp) is already in rbp */
    /* rdx = val pointer (aligned) */
    /* r14 = col pointer */
    /* rsi = current index */

.L_vector_loop:
    /* Load 4 vals */
    vmovupd (%rdx), %ymm1           /* val[i..i+3] */
    /* Load 4 column indices */
    movq    (%r14,%rsi,8), %r8      /* col[i] */
    movq    8(%r14,%rsi,8), %r9     /* col[i+1] */
    movq    16(%r14,%rsi,8), %r10   /* col[i+2] */
    movq    24(%r14,%rsi,8), %r11   /* col[i+3] */

    /* Gather 4 x values */
    vmovsd  (%rbp,%r8,8), %xmm2     /* x[col[i]]   */
    vmovsd  (%rbp,%r9,8), %xmm3     /* x[col[i+1]] */
    vmovsd  (%rbp,%r10,8), %xmm4    /* x[col[i+2]] */
    vmovsd  (%rbp,%r11,8), %xmm5    /* x[col[i+3]] */

    /* Pack x values into ymm register */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2  /* ymm2 = [x0, x1] */
    vinsertf128 $1, %xmm5, %ymm4, %ymm4  /* ymm4 = [x2, x3] */
    vperm2f128  $0x20, %ymm4, %ymm2, %ymm2 /* ymm2 = [x0, x1, x2, x3] */
    /* Alternative pack (simpler shuffle logic): */
    /* vunpcklpd %xmm3, %xmm2, %xmm2 -> [x0, x1] */
    /* vunpcklpd %xmm5, %xmm4, %xmm4 -> [x2, x3] */
    /* vinsertf128 $1, %xmm4, %ymm2, %ymm2 -> [x0, x1, x2, x3] */
    /* Let's use the insert/permute approach above or shuffle. */
    /* Actually, vpermpd or vshufpd might be better but requires compile-time constants. */
    /* Let's stick to scalar loads + inserts for generality. */
    /* Correction: vinsertf128 $1, %xmm3, %ymm2, %ymm2 puts xmm3 in high lane of ymm2. */
    /* Then vinsertf128 $1, %xmm5, %ymm4, %ymm4 puts xmm5 in high lane of ymm4. */
    /* vperm2f128 $0x20, %ymm4, %ymm2, %ymm2 takes low 128 of ymm2 and low 128 of ymm4? No. */
    /* vperm2f128 imm8: src1=ymm2, src2=ymm4. Result[127:0] = src1[127:0] (imm8[1:0]=0). Result[255:128] = src2[127:0] (imm8[5:4]=2). */
    /* So $0x20 = 00 10 00 00. Selects src1 low, src2 low. That works if ymm2=[x0,x1], ymm4=[x2,x3]. Result=[x0,x1,x2,x3]. */

    vperm2f128  $0x20, %ymm4, %ymm2, %ymm2  /* ymm2 = packed x values */

    /* Multiply and accumulate */
    vmulpd    %ymm2, %ymm1, %ymm1           /* val * x */
    vaddpd    %ymm1, %ymm0, %ymm0           /* sum += ... (ymm0 holds 4 partial sums) */

    /* Advance pointers */
    addq    $32, %rdx                       /* val += 4 */
    addq    $4, %rsi                        /* index += 4 */
    decq    %rcx
    jne     .L_vector_loop

    /* Horizontal sum of ymm0 (4 partial sums) -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1           /* High 128 bits */
    vaddpd    %xmm1, %xmm0, %xmm0           /* Add high to low */
    vhaddpd   %xmm0, %xmm0, %xmm0           /* Horizontal add: [a+b, c+d] -> but we want scalar */
    /* vhaddpd adds pairs: xmm0[63:0] = xmm0[63:0] + xmm0[127:64] */
    /* After vaddpd: xmm0 = [s0+s2, s1+s3] */
    /* vhaddpd: xmm0[63:0] = (s0+s2) + (s1+s3) = total sum. */

.L_scalar_cleanup:
    /* Handle remaining 1, 2, or 3 elements */
    andq    $3, %rdi                        /* rdi = nnz % 4 */
    je      .L_store_result

.L_scalar_loop:
    vmovsd  (%rdx), %xmm1
    movq    (%r14,%rsi,8), %rcx
    vmovsd  (%rbp,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    incq    %rsi
    decq    %rdi
    jne     .L_scalar_loop

.L_store_result:
    /* Store sum to y[i] */
    vmovsd  %xmm0, (%rbx,%rax,8)

    /* Next row */
    incq    %rax
    cmpq    %r12, %rax
    jne     .L_outer_loop

.L_done:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
