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
    /* Arguments (System V AMD64 ABI):
       rdi = nrows
       rsi = ncols
       rdx = rowptr
       rcx = col
       r8  = val
       r9  = x
       y   = 8(%rsp) (on entry, before pushes)
    */

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp

    /* Adjusted offsets for stack args:
       Original rsp + 8 (y)
       After 6 pushes (-48) and sub 24 (-24) = -72
       So y is at rsp + 80
    */
    movq 80(%rsp), %rbp    /* rbp = y */

    /* Save loop bounds and pointers */
    movq %rdi, %r13        /* r13 = nrows */
    movq %rcx, %r14        /* r14 = col */
    movq %r8,  %r15        /* r15 = val */
    movq %r9,  %r12        /* r12 = x*/
    
    /* y buffer pointer - we'll treat x as a scalar constant base and load row data via pointers.
       To speed up the inner loop, we advance pointers directly.
    */

    xor %ebx, %ebx         /* i = 0 */

.Lrow_loop:
    cmpq %r13, %rbx
    jge .Ldone

    /* Load row start k and end_k */
    movq (%rdx, %rbx, 8), %r10      /* k = rowptr[i] */
    movq 8(%rdx, %rbx, 8), %r11     /* end_k = rowptr[i+1] */

    /* If row is empty, store 0.0 and continue */
    cmpq %r10, %r11
    je .Lempty_row

    /* Prepare inner pointers and accumulators */
    /* rdx is replayed as limit pointer for simplicity, but we keep rdx safe.
       We can compute limit in temp register.
       
       ptr_val = val + k*8
       ptr_col = col + k*8
       limit   = val + end_k*8
    */
    
    leaq (%r15, %r10, 8), %rcx    /* rcx = val_ptr */
    leaq (%r14, %r10, 8), %rsi    /* rsi = col_ptr */
    leaq (%r15, %r11, 8), %rax    /* rax = limit_ptr */

    /* Initialize accumulators */
    vxorpd %ymm0, %ymm0, %ymm0   /* acc1 */
    vxorpd %ymm1, %ymm1, %ymm1   /* acc2 */

    /* Check how many elements it has (limit - val_ptr) / 8 */
    movq %rax, %r8
    subq %rcx, %r8               /* byte difference */
    
    /* If we have < 8 elements (64 bytes), just tail */
    cmp $64, %r8
    jl .Ltail_loop

    /* AVX2 Block of 8 elements */
.Linner_simd:
    /* Reclalulate left limit */
    movq %rax, %r8
    subq %rcx, %r8
    cmp $64, %r8
    jl .Ltail_loop

    /* Load 8 values. 
       ymm2 = val[0..3]
       ymm3 = val[4..7]
    */
    vmovupd (%rcx), %ymm2
    vmovupd 32(%rcx), %ymm3

    /* Gather x[col[k]].
       This requires scalar loads and construction because AVX2 Vgather is hard to tune without profiling
       on scheduler, but we can do scalar loads building up XMMs (which is fast and standard).
    */
    
    /* Construct X0 for ymm2 (4 lanes) */
    movq 0(%rsi), %r9
    movq 8(%rsi), %r10
    movq 16(%rsi), %r11
    movq 24(%rsi), %r15
    
    vmovsd (%r12, %r9, 8), %xmm4
    vmovsd (%r12, %r10, 8), %xmm5
    vmovsd (%r12, %r11, 8), %xmm6
    vmovsd (%r12, %r15, 8), %xmm7

    vunpcklpd %xmm5, %xmm4, %xmm4 
    vunpcklpd %xmm7, %xmm6, %xmm6 
    vinsertf128 $1, %xmm6, %ymm4, %ymm4

    /* Construct X1 for ymm3 (4 lanes) */
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %r15

    vmovsd (%r12, %r9, 8), %xmm5
    vmovsd (%r12, %r10, 8), %xmm6
    vmovsd (%r12, %r11, 8), %xmm7
    vmovsd (%r12, %r15, 8), %xmm8

    vunpcklpd %xmm6, %xmm5, %xmm5 
    vunpcklpd %xmm8, %xmm7, %xmm7 
    vinsertf128 $1, %xmm7, %ymm5, %ymm5
    
    /* FMA */
    vfmadd231pd %ymm2, %ymm4, %ymm0
    vfmadd231pd %ymm3, %ymm5, %ymm1

    add $64, %rcx
    add $64, %rsi
    jmp .Linner_simd

.Ltail_loop:
    cmp %rax, %rcx
    jge .Lreduce

    /* val[k] */
    vmovsd (%rcx), %xmm2

    /* col[k] */
    movq (%rsi), %r9

    /* x[col[k]] */
    vmovsd (%r12, %r9, 8), %xmm3

    /* acc += val * x */
    vfmadd231sd %xmm2, %xmm3, %xmm0

    add $8, %rcx
    add $8, %rsi
    jmp .Ltail_loop

.Lreduce:
    /* Horizontal sum of ymm0 and ymm1 */
    vaddpd %ymm1, %ymm0, %ymm0     /* acc1 + acc2 */

    /* extract lanes64-128 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    /* horizontal add within xmm0 */
    vpermilpd $0x1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    /* Store result */
    vmovsd %xmm0, (%rbp, %rbx, 8)

    /* Increment row */
    incq %rbx
    jmp .Lrow_loop

.Lempty_row:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp, %rbx, 8)
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spmv, .-spmv
