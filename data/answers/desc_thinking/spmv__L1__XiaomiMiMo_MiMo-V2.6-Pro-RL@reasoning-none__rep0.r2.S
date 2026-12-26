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
       8(%rsp) = y (on entry)
    */

    /* Preserve stack alignment and registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    /* 
       Recalculate 7th arg (y) offset:
       We pushed 6 registers = 48 bytes
       We subtracted 8 bytes = 8 bytes
       Total shift = 56 bytes.
       Original location was 8(%rsp) (return addr is 0(%rsp)).
       New location is 8(%rsp) + 56 = 64(%rsp).
    */
    movq 64(%rsp), %r13   /* r13 = y */

    /* 
       Fixed register allocation:
       rdi -> rbp:  nrows
       rdx -> r14:  rowptr (base)
       rcx -> r12:  col (base)
       r8  -> r15:  val (base)
       r9           x (base, caller-clobbered but safe inside as no calls)
       r13:         y (base)
    */
    movq %rdi, %rbp
    movq %rdx, %r14
    movq %rcx, %r12
    movq %r8,  %r15

    xorq %rbx, %rbx   /* i = 0 */

.Lrow_loop:
    cmpq %rbp, %rbx
    jge .Ldone

    /* Load k and end_k */
    movq (%r14, %rbx, 8), %r10    /* k = rowptr[i] */
    movq 8(%r14, %rbx, 8), %r11   /* end_k = rowptr[i+1] */

    cmpq %r10, %r11
    je .Lempty_row

    /* 
       Compute pointers:
       ptr_val = val + k * 8
       ptr_col = col + k * 8
       limit   = val + end_k * 8
    */
    leaq (%r15, %r10, 8), %r8     /* r8 = val_ptr */
    leaq (%r12, %r10, 8), %rdx    /* rdx = col_ptr */
    leaq (%r15, %r11, 8), %rsi    /* rsi = limit_ptr */

    /* Initialize accumulators */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    /* Compute byte difference (limit - val_ptr) */
    movq %rsi, %r10
    subq %r8, %r10
    cmpq $64, %r10
    jl .Ltail_loop

.Linner_simd:
    /* Check remaining distance */
    movq %rsi, %r10
    subq %r8, %r10
    cmpq $64, %r10
    jl .Ltail_loop

    /* Load 8 consecutive double val[k] values */
    vmovupd (%r8), %ymm2
    vmovupd 32(%r8), %ymm3

    /* 
       Gather x[col[k]] for these 8 elements
       We'll build an X vector in ymm4 (first 4) and ymm5 (next 4).
    */
    
    /* First 4 columns */
    movq (%rdx), %r10
    movq 8(%rdx), %r11
    movq 16(%rdx), %rax
    movq 24(%rdx), %rcx
    
    vmovsd (%r9, %r10, 8), %xmm4
    vmovsd (%r9, %r11, 8), %xmm6
    vmovsd (%r9, %rax, 8), %xmm7
    vmovsd (%r9, %rcx, 8), %xmm8
    
    vunpcklpd %xmm6, %xmm4, %xmm4   /* xmm4 = [x0, x1] */
    vunpcklpd %xmm8, %xmm7, %xmm7   /* xmm7 = [x2, x3] */
    vinsertf128 $1, %xmm7, %ymm4, %ymm4 /* ymm4 = [x0, x1, x2, x3] */

    /* Next 4 columns */
    movq 32(%rdx), %r10
    movq 40(%rdx), %r11
    movq 48(%rdx), %rax
    movq 56(%rdx), %rcx
    
    vmovsd (%r9, %r10, 8), %xmm5
    vmovsd (%r9, %r11, 8), %xmm6
    vmovsd (%r9, %rax, 8), %xmm7
    vmovsd (%r9, %rcx, 8), %xmm8
    
    vunpcklpd %xmm6, %xmm5, %xmm5   /* xmm5 = [x4, x5] */
    vunpcklpd %xmm8, %xmm7, %xmm7   /* xmm7 = [x6, x7] */
    vinsertf128 $1, %xmm7, %ymm5, %ymm5 /* ymm5 = [x4, x5, x6, x7] */

    /* 
       Perform FMA:
       acc1 += val[0..3] * x[0..3]
       acc2 += val[4..7] * x[4..7]
    */
    vfmadd231pd %ymm2, %ymm4, %ymm0
    vfmadd231pd %ymm3, %ymm5, %ymm1

    /* Advance pointers */
    addq $64, %r8
    addq $64, %rdx
    jmp .Linner_simd

.Ltail_loop:
    cmpq %rsi, %r8
    jge .Lreduce

    /* val_ptr */
    vmovsd (%r8), %xmm2

    /* col_ptr */
    movq (%rdx), %r10

    /* x[col[k]] */
    vmovsd (%r9, %r10, 8), %xmm3

    /* acc += val * x */
    vfmadd231sd %xmm2, %xmm3, %xmm0

    addq $8, %r8
    addq $8, %rdx
    jmp .Ltail_loop

.Lreduce:
    /* Horizontal sum of ymm0 and ymm1 */
    vaddpd %ymm1, %ymm0, %ymm0

    /* Extract upper 128 bits of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    /* Horizontal add within xmm0 */
    vpermilpd $0x1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    /* Store y[i] */
    vmovsd %xmm0, (%r13, %rbx, 8)

    incq %rbx
    jmp .Lrow_loop

.Lempty_row:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13, %rbx, 8)
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret

.size spmv, .-spmv
