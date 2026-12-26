/* gemver: System V AMD64 ABI
   Args:
     rdi = long n
     xmm0 = double alpha
     xmm1 = double beta
     rsi  = double *A
     rdx  = const double *u1
     rcx  = const double *v1
     r8   = const double *u2
     r9   = const double *v2
     stack+8 = double *w
     stack+16 = double *x
     stack+24 = const double *y
     stack+32 = const double *z
*/

.globl gemver
.text
gemver:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* stack base at rsp: w at rsp+56, x at rsp+64, y at rsp+72, z at rsp+80 */

    subq $32, %rsp
    /* now: w at rsp+88, x at rsp+96, y at rsp+104, z at rsp+112 */

    movsd %xmm0, (%rsp)        /* alpha */
    movsd %xmm1, 8(%rsp)       /* beta */

    /* permanent map
       r15 = n
       r14 = A
       rbx = u1
       r13 = v1
       r12 = u2
       rbp = v2
       w   = r8  */
    movq %rdi, %r15
    movq %rsi, %r14
    movq %rdx, %rbx
    movq %rcx, %r13
    movq %r8,  %r12
    movq %r9,  %rbp

    movq 88(%rsp),  %r8        /* w  */
    movq 96(%rsp),  %r9        /* x  (temp) */
    movq 104(%rsp), %r10       /* y  (temp) */
    movq 112(%rsp), %r11       /* z  (temp) */

    movq %r9,  24(%rsp)        /* x saved to stack */
    movq %r10, 16(%rsp)        /* y saved to stack */
    movq %r11, 32(%rsp)        /* z saved to stack (fence in place) */

    cmpq $0, %r15
    jle .Ldone

    /* ====================================================================
       Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
       ==================================================================== */
    xorq %rax, %rax               /* i = 0 */
.Lp1_i:
    cmpq %r15, %rax
    jge .Lp2_begin

    movsd (%rbx,%rax,8), %xmm4    /* u1[i] */
    movsd (%r12,%rax,8), %xmm5    /* u2[i] */
    vbroadcastsd %xmm4, %ymm2     /* 4 lanes of u1[i] */
    vbroadcastsd %xmm5, %ymm3     /* 4 lanes of u2[i] */

    movq %rax, %r10
    imulq %r15, %r10              /* r10 = i*n */
    leaq (%r14,%r10,8), %rdi      /* rdi = &A[i][0] */

    movq %r15, %r11
    andq $-4, %r11                /* r11 = n & ~3  (multiple of 4) */
    xorq %r10, %r10               /* j = 0 */

    cmpq $4, %r11
    jl .Lp1_sc

    .p2align 4
.Lp1_vec:
    vmovupd (%rbp,%r10,8), %ymm0  /* v2[j..j+3] */
    vmovupd (%r13,%r10,8), %ymm1  /* v1[j..j+3] */
    vmulpd %ymm3, %ymm0, %ymm0    /* u2[i]*v2 */
    vmulpd %ymm2, %ymm1, %ymm1    /* u1[i]*v1 */
    vaddpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdi,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%r10,8)
    addq $4, %r10
    cmpq %r10, %r11
    jg  .Lp1_vec

.Lp1_sc:
    movsd (%rbx,%rax,8), %xmm5     /* u1[i] */
    movsd (%r12,%rax,8), %xmm6     /* u2[i] */
.Lp1_sc_loop:
    cmpq %r15, %r10
    jge .Lp1_next
    movsd %xmm5, %xmm0            /* u1[i] */
    movsd %xmm6, %xmm1            /* u2[i] */
    mulsd (%r13,%r10,8), %xmm0    /* u1[i]*v1[j] */
    mulsd (%rbp,%r10,8), %xmm1    /* u2[i]*v2[j] */
    addsd %xmm1, %xmm0
    addsd (%rdi,%r10,8), %xmm0
    movsd %xmm0, (%rdi,%r10,8)
    incq %r10
    jmp .Lp1_sc_loop

.Lp1_next:
    incq %rax
    jmp .Lp1_i

    /* ====================================================================
       Part 2: x[i] += beta * sum_j A[j][i]*y[j]
       Column access on A (row-major) -- strided, sc
       ==================================================================== */
.Lp2_begin:
    movq 16(%rsp), %r10           /* r10 = y */
    movq 24(%rsp), %r12           /* r12 = x */
    xorq %rax, %rax               /* i = 0 */

.Lp2_i:
    cmpq %r15, %rax
    jge .Lp3_begin

    xorq %r11, %r11               /* j = 0 */
    xorpd %xmm0, %xmm0            /* acc = 0 */
    movq %rax, %rdi               /* rdi = i (kept for index calc) */
    movq %rax, %rsi
    imulq %r15, %rsi               /* rsi = i*n, used below as offset base */
    imulq %r15, %r15

.Lp2_j:
    cmpq $0, %r15
    jle .Lp2_jdone

    movq %rsi, %r9                /* r9 = i*n (j*stride gets added later) */
    movq %r11, %r9
    imulq %r15, %r9
    addq %rdi, %r9               /* r9 = j*n + i */
    movsd (%r14,%r9,8), %xmm1    /* A[j][i] */
    mulsd (%r10,%r11,8), %xmm1    /* *y[j] */
    addsd %xmm1, %xmm0
    incq %r11
    jmp .Lp2_j

.Lp2_jdone:
    mulsd 8(%rsp), %xmm0          /* *beta */
    addsd (%r12,%rdi,8), %xmm0
    movsd %xmm0, (%r12,%rdi,8)
    movq %rdi, %rax
    incq %rax
    jmp .Lp2_i

    /* ====================================================================
       Part 3: x[i] += z[i]
       ==================================================================== */
.Lp3_begin:
    movq 32(%rsp), %r10           /* r10 = z */
    movq 24(%rsp), %r12           /* r12 = x */
    xorq %rax, %rax

.Lp3_vec:
    movq %r15, %r11
    subq %rax, %r11
    cmpq $4, %r11
    jl  .Lp3_sc

    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r10,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax,8)
    addq $4, %rax
    jmp .Lp3_vec

.Lp3_sc:
    cmpq %r15, %rax
    jge .Lp4_begin
    movsd (%r12,%rax,8), %xmm0
    addsd (%r10,%rax,8), %xmm0
    movsd %xmm0, (%r12,%rax,8)
    incq %rax
    jmp .Lp3_sc

    /* ====================================================================
       Part 4: w[i] += alpha * sum_j A[i][j]*x[j]
       ==================================================================== */
.Lp4_begin:
    movq 24(%rsp), %r12           /* r12 = x */
    xorq %rax, %rax               /* i = 0 */

.Lp4_i:
    cmpq %r15, %rax
    jge .Ldone

    movq %rax, %r10
    imulq %r15, %r10
    leaq (%r14,%r10,8), %rdi      /* rdi = &A[i][0] */

    xorpd %xmm0, %xmm0            /* acc = 0 */
    xorq %r11, %r11               /* j = 0 */
    movq %r15, %r10
    andq $-4, %r10                /* multiple of 4 */

    cmpq $4, %r10
    jl  .Lp4_sc

    vpxor %ymm1, %ymm1, %ymm1
.Lp4_vec:
    vmovupd (%rdi,%r11,8), %ymm0
    vmovupd (%r12,%r11,8), %ymm2
    vmulpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    addq $4, %r11
    cmpq %r11, %r10
    jg  .Lp4_vec

    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vunpcklpd %xmm1, %xmm1, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0

.Lp4_sc:
    cmpq %r15, %r11
    jge .Lp4_done
    movsd (%rdi,%r11,8), %xmm2
    mulsd (%r12,%r11,8), %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    jmp .Lp4_sc

.Lp4_done:
    mulsd (%rsp), %xmm0           /* *alpha */
    addsd (%r8,%rax,8), %xmm0
    movsd %xmm0, (%r8,%rax,8)
    incq %rax
    jmp .Lp4_i

.Ldone:
    vzeroupper
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
