/*
   void spmv(long nrows, long ncols,
             const long *rowptr, const long *col,
             const double *val, const double *x,
             double *y);
*/

.text
.globl spmv
.type spmv, @function
spmv:
    /* Arguments:
       rdi = nrows
       rsi = ncols
       rdx = rowptr
       rcx = col
       r8  = val
       r9  = x
       y   = 8(%rsp)

       We will use:
       rbp (callee saved) for y
       rbx (callee saved) for the row pointer counter (i)
    */

    push %rbp
    push %rbx
    sub $24, %rsp          /* Align stack to 16 bytes (push rbp, push rbx, sub 8) */

    movq 32(%rsp), %rbp    /* Load y */

    /* Initialize
       rbx = index i (0)
       rdi = nrows
    */
    xor %ebx, %ebx

.Lrow_loop:
    cmpq %rdi, %rbx        /* i < nrows ? */
    jge .Ldone

    /* Load rowptr[i] and rowptr[i+1] */
    movq (%rdx, %rbx, 8), %r10   /* k = rowptr[i] */
    movq 8(%rdx, %rbx, 8), %r11  /* end_k = rowptr[i+1] */

    /* If row is empty, output 0.0 and continue */
    cmpq %r10, %r11
    je .Lempty_row

    /* Prepare pointers and limits for inner loop */
    leaq (%r8, %r10, 8), %rcx    /* val_ptr = val + k*8 */
    leaq (%rcx, %r11, 8), %rdx   /* temp = val + end_k*8 (Wait, this is wrong, r11 is absolute index, not offset) */

    /* SIMD Handling */

    /* Initialize accumulators */
    vxorpd %ymm0, %ymm0, %ymm0   /* acc1 */
    vxorpd %ymm1, %ymm1, %ymm1   /* acc2 */

    /* Calculate limit pointer: val + rowptr[i+1] * 8 */
    movq %r11, %rdx
    shl $3, %rdx
    addq %r8, %rdx

    /* Align val_ptr for masking and simpler logic */
    /* We process up to 4 elements at a time. */

.Linner_simd:
    /* Check if we have at least 4 elements left */
    /* limit - ptr >= 32 ? */
    movq %rdx, %rax
    subq %rcx, %rax
    cmp $32, %rax
    jl .Linner_tail

    /* Load 4 values */
    vmovupd (%rcx), %ymm2

    /* Load 4 column indices */
    movq (%r10), %rax
    movq 8(%r10), %rsi
    movq 16(%r10), %r11   /* r11 is scratch now */
    movq 24(%r10), %rbp   /* rbp is scratch now, y is saved in stack */

    /* Gather x[col] */
    /* x is in r9 */
    movsd (%r9, %rax, 8), %xmm3
    movsd (%r9, %rsi, 8), %xmm4
    movsd (%r9, %r11, 8), %xmm5
    movsd (%r9, %rbp, 8), %xmm6

    /* Construct x vector in ymm3 */
    unpcklpd %xmm4, %xmm3    /* xmm3 = x0, x1 */
    unpcklpd %xmm6, %xmm5    /* xmm5 = x2, x3 */
    vinsertf128 $1, %xmm5, %ymm3, %ymm3 /* ymm3 = x0, x1, x2, x3 */

    /* Multiply and Accumulate */
    vfmadd231pd %ymm2, %ymm3, %ymm0

    /* Advance pointers */
    add $32, %rcx
    add $32, %r10
    jmp .Linner_simd

.Linner_tail:
    /* Handle remaining elements (< 4) */

    /* Check if ptr == end */
    cmpq %rdx, %rcx
    jge .Lreduce

    /* Loop one by one or handle 2/4 for AVX2? */
    /* Scalar is simpler and fast enough for tail */

.Ltail_loop:
    cmpq %rdx, %rcx
    jge .Lreduce

    /* val[k] */
    vmovsd (%rcx), %xmm2

    /* col[k] */
    movq (%r10), %rax

    /* x[col[k]] */
    vmovsd (%r9, %rax, 8), %xmm3

    /* acc += val * x */
    vfmadd231sd %xmm2, %xmm3, %xmm0

    add $8, %rcx
    add $8, %r10
    jmp .Ltail_loop

.Lreduce:
    /* Horizontal sum of ymm0 */
    /* ymm0 has 4 doubles. */
    /* We only used ymm0, so reduce it. */
    
    /* Merging 0 and 1? No, we only used 0. */
    /* Extract upper 128 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0        /* xmm0 = sum_lane01, sum_lane23 */

    /* Horizontal add within xmm0 */
    vpermilpd $0x1, %xmm0, %xmm1      /* xmm1 = sum_lane1, sum_lane0 */
    vaddsd %xmm1, %xmm0, %xmm0        /* xmm0 = total */

    /* Store result */
    movq 32(%rsp), %rbp   /* Reload y */
    vmovsd %xmm0, (%rbp, %rbx, 8)

    /* Increment row */
    incq %rbx
    jmp .Lrow_loop

.Lempty_row:
    movq 32(%rsp), %rbp   /* Reload y */
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp, %rbx, 8)
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    add $24, %rsp
    pop %rbx
    pop %rbp
    ret

.size spmv, .-spmv
