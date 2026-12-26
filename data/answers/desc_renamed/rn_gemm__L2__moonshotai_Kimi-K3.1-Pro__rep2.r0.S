.text
.globl blend_product
.type blend_product, @function

blend_product:
    /* System V arguments:
       rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows,
       xmm1 = t, r8 = cols, r9 = inner. */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    vbroadcastsd %xmm0, %ymm14       /* ymm14 = [s,s,s,s] */
    vbroadcastsd %xmm1, %ymm15       /* ymm15 = [t,t,t,t] */

    movq    %rcx, %r10
    shlq    $3, %r10                 /* r10 = rows * sizeof(double) */

    movq    %rcx, %r11
    andq    $-4, %r11
    shlq    $3, %r11                 /* byte limit for four-row vectors */

.Lcolumn_loop:
    xorl    %ebx, %ebx               /* byte offset of row i */

.Lvector_row_loop:
    cmpq    %r11, %rbx
    jae     .Lscalar_row_loop

    /* Accumulate four rows of one output column. */
    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%rsi,%rbx), %r13        /* &U[i,0] */
    movq    %rdx, %r14               /* &V[0,j] */
    movq    %r9, %r12                /* k = inner */

.Lvector_inner_loop:
    vmovupd (%r13), %ymm1            /* U[i:i+4,k] */
    vbroadcastsd (%r14), %ymm2       /* V[k,j] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    %r10, %r13               /* next column of U */
    addq    $8, %r14                 /* next row of V */
    decq    %r12
    jnz     .Lvector_inner_loop

    /* P[i:i+4,j] = s * accumulator + t * P[i:i+4,j]. */
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd (%rdi,%rbx), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rbx)

    addq    $32, %rbx
    jmp     .Lvector_row_loop

.Lscalar_row_loop:
    cmpq    %r10, %rbx
    jae     .Lcolumn_done

    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%rsi,%rbx), %r13        /* &U[i,0] */
    movq    %rdx, %r14               /* &V[0,j] */
    movq    %r9, %r12

.Lscalar_inner_loop:
    vmovsd  (%r13), %xmm1
    vmulsd  (%r14), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    %r10, %r13
    addq    $8, %r14
    decq    %r12
    jnz     .Lscalar_inner_loop

    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  (%rdi,%rbx), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rbx)

    addq    $8, %rbx
    jmp     .Lscalar_row_loop

.Lcolumn_done:
    addq    %r10, %rdi               /* next column of P */
    movq    %r14, %rdx               /* next column of V */
    decq    %r8
    jnz     .Lcolumn_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size blend_product, .-blend_product
.section .note.GNU-stack,"",@progbits
