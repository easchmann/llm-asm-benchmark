/* spmv.S
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * x86-64 Linux, System V ABI, GNU as, AT&T syntax.
 * Uses AVX2 (256-bit, vgatherqpd with 64-bit indices) + scalar cleanup.
 *
 * Arguments:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     8(%rsp) = y
 *
 * Register use:
 *   rsi = y (loaded from stack slot before the push)
 *   r10 = i            r11 = rend = rowptr[i+1]
 *   rax = k            rbx = vector bound (rend-3) / scalar col index
 *   ymm0 = accumulator   ymm1 = val/product   ymm2 = col indices
 *   ymm3 = gathered x    ymm4 = gather mask    xmm5 = scratch
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    mov     8(%rsp), %rsi           /* y (fetch before pushing)          */
    push    %rbx                    /* save the one callee-saved reg     */
    xor     %r10d, %r10d            /* i = 0                             */

.Louter_loop:
    cmp     %rdi, %r10              /* while (i < nrows)                 */
    jge     .Ldone

    mov     (%rdx,%r10,8), %rax     /* k    = rowptr[i]                  */
    mov     8(%rdx,%r10,8), %r11    /* rend = rowptr[i+1]                */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0                   */
    lea     -3(%r11), %rbx          /* bound: k < rend-3  <=>  k+4 <= rend */

    /* --- 4-wide AVX2 main loop over k --- */
.Lvector_loop:
    cmp     %rbx, %rax
    jge     .Lreduce                /* fewer than 4 elements left        */
    vpcmpeqd %ymm4, %ymm4, %ymm4    /* all-ones mask (gather zeroes it)  */
    vmovdqu (%rcx,%rax,8), %ymm2    /* col[k..k+3]  (4 x long)           */
    vmovupd (%r8,%rax,8), %ymm1     /* val[k..k+3]  (4 x double)         */
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3   /* x[col[k..k+3]]           */
    vmulpd  %ymm3, %ymm1, %ymm1     /* val * x                           */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate                        */
    add     $4, %rax
    jmp     .Lvector_loop

    /* --- horizontal reduction: partial sum -> low lane of xmm0 --- */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0     /* lane0+lane2, lane1+lane3          */
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0     /* total in xmm0 low (+0.0 if empty) */

    /* --- scalar cleanup for remaining 0..3 elements --- */
.Ltail_loop:
    cmp     %r11, %rax
    jge     .Lstore                 /* while (k < rend)                  */
    mov     (%rcx,%rax,8), %rbx     /* j = col[k]                        */
    vmovsd  (%r9,%rbx,8), %xmm5     /* x[j]                              */
    vmulsd  (%r8,%rax,8), %xmm5, %xmm5   /* x[j] * val[k]                */
    vaddsd  %xmm5, %xmm0, %xmm0
    add     $1, %rax
    jmp     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rsi,%r10,8)    /* y[i] = row sum                    */
    add     $1, %r10
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    pop     %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
