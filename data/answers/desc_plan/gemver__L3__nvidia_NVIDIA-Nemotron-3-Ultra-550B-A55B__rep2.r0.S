/* gemver.S - AVX2 implementation of gemver kernel */
#include <sys/asm.h>

.globl gemver
.type gemver, @function
gemver:
    /* ---- Prologue: save callee-saved registers & stack args ---- */
    pushq   %rbx                    /* save RBX (will hold n) */
    pushq   %rbp                    /* save RBP (will hold v2 / w) */
    pushq   %r12                    /* save R12 (will hold A) */
    pushq   %r13                    /* save R13 (will hold u1 / y / w) */
    pushq   %r14                    /* save R14 (will hold v1 / x) */
    pushq   %r15                    /* save R15 (will hold u2 / z) */
    subq    $16, %rsp               /* align stack, space for alpha/beta */
    vmovsd  %xmm0, (%rsp)           /* store alpha at [rsp] */
    vmovsd  %xmm1, 8(%rsp)          /* store beta  at [rsp+8] */

    /* ---- Move register arguments into callee-saved registers ---- */
    movq    %rdi, %rbx              /* RBX = n */
    movq    %rsi, %r12              /* R12 = A (base) */
    movq    %rdx, %r13              /* R13 = u1 */
    movq    %rcx, %r14              /* R14 = v1 */
    movq    %r8,  %r15              /* R15 = u2 */
    movq    %r9,  %rbp              /* RBP = v2 */
    leaq    (,%rbx,8), %r11         /* R11 = row_stride = n * 8 */

    /* ---- Stack arguments (w, x, y, z) are at fixed offsets from RSP ---- */
    /* After pushes+sub: [rsp]=alpha, [rsp+8]=beta, [rsp+16]=r15, [rsp+24]=r14,
       [rsp+32]=r13, [rsp+40]=r12, [rsp+48]=rbp, [rsp+56]=rbx, [rsp+64]=ret,
       [rsp+72]=w, [rsp+80]=x, [rsp+88]=y, [rsp+96]=z */

    /* ================================================================
     * Loop 1: A += u1*v1^T + u2*v2^T   (outer products)
     * ================================================================ */
    movq    %r12, %r10              /* row_ptr = A */
    xorq    %rcx, %rcx              /* i = 0 */

.Louter1:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%r13,%rcx,8), %xmm0    /* load u1[i] */
    vmovsd  (%r15,%rcx,8), %xmm1    /* load u2[i] */
    vbroadcastsd %xmm0, %ymm0       /* YMM0 = u1[i] */
    vbroadcastsd %xmm1, %ymm1       /* YMM1 = u2[i] */

    movq    %r14, %rdx              /* v1_ptr = v1 */
    movq    %rbp, %r8               /* v2_ptr = v2 */
    movq    %r10, %r9               /* a_ptr  = row_ptr */

    movl    %ebx, %eax
    shrl    $2, %eax                /* n_vec = n >> 2 */
    testl   %eax, %eax
    jz      .Lscalar1               /* skip vector loop if n < 4 */

.Lvec1:
    vmovupd (%rdx), %ymm2           /* load 4 v1 */
    vmovupd (%r8),  %ymm3           /* load 4 v2 */
    vmulpd  %ymm0, %ymm2, %ymm2     /* u1[i] * v1 */
    vmulpd  %ymm1, %ymm3, %ymm3     /* u2[i] * v2 */
    vaddpd  %ymm3, %ymm2, %ymm2     /* combined rank-1 update */
    vmovupd (%r9), %ymm5            /* load 4 A */
    vaddpd  %ymm2, %ymm5, %ymm5     /* A += update */
    vmovupd %ymm5, (%r9)            /* store */
    addq    $32, %rdx
    addq    $32, %r8
    addq    $32, %r9
    decl    %eax
    jnz     .Lvec1

.Lscalar1:
    movl    %ebx, %edx
    andl    $3, %edx                /* remainder = n & 3 */
    testl   %edx, %edx
    jz      .Louter1_next
    movl    %edx, %esi              /* scalar loop counter */
    /* XMM0/XMM1 still hold u1[i], u2[i] in low 64 bits */
.Lscalar1_loop:
    vmovsd  (%rdx), %xmm2           /* v1[j] */
    vmovsd  (%r8),  %xmm3           /* v2[j] */
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r9), %xmm3            /* A[i,j] */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9)
    addq    $8, %rdx
    addq    $8, %r8
    addq    $8, %r9
    decl    %esi
    jnz     .Lscalar1_loop

.Louter1_next:
    incq    %rcx
    addq    %r11, %r10              /* row_ptr += n*8 */
    cmpq    %rbx, %rcx
    jl      .Louter1

    /* ================================================================
     * Loop 2: x += beta * A^T * y + z
     * ================================================================ */
    /* Reload pointers for next phase */
    movq    72(%rsp), %rbp          /* w base (keep in RBP for later) */
    movq    80(%rsp), %r14          /* x base */
    movq    88(%rsp), %r13          /* y base */
    movq    96(%rsp), %r15          /* z base */
    vmovsd  8(%rsp), %xmm1          /* reload beta */

    xorq    %rcx, %rcx              /* j = 0 */
    movq    %r12, %r10              /* row_ptr = A */

.Louter2:
    /* Load y[j] and compute beta*y[j] */
    vmovsd  (%r13,%rcx,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0     /* xmm0 = beta * y[j] */
    vbroadcastsd %xmm0, %ymm0       /* broadcast to YMM0 */

    movq    %r14, %rdx              /* x_ptr = x */
    movq    %r10, %r8               /* a_ptr = current row of A */

    movl    %ebx, %eax
    shrl    $2, %eax                /* n_vec */
    testl   %eax, %eax
    jz      .Lscalar2

.Lvec2:
    vmovupd (%rdx), %ymm2           /* load 4 x */
    vmovupd (%r8),  %ymm3           /* load 4 A */
    vmulpd  %ymm0, %ymm3, %ymm3     /* beta*y[j] * A */
    vaddpd  %ymm3, %ymm2, %ymm2     /* x += ... */
    vmovupd %ymm2, (%rdx)           /* store x */
    addq    $32, %rdx
    addq    $32, %r8
    decl    %eax
    jnz     .Lvec2

.Lscalar2:
    movl    %ebx, %edx
    andl    $3, %edx
    testl   %edx, %edx
    jz      .Louter2_next
    movl    %edx, %esi
    /* XMM0 low 64 bits = beta*y[j] */
.Lscalar2_loop:
    vmovsd  (%rdx), %xmm2           /* x[j] */
    vmovsd  (%r8),  %xmm3           /* A[j,i] */
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdx
    addq    $8, %r8
    decl    %esi
    jnz     .Lscalar2_loop

.Louter2_next:
    incq    %rcx
    addq    %r11, %r10              /* row_ptr += n*8 */
    cmpq    %rbx, %rcx
    jl      .Louter2

    /* ---- Add z to x (vectorised) ---- */
    movq    %r14, %rdx              /* x_ptr = x */
    movq    %r15, %r8               /* z_ptr = z */
    movl    %ebx, %eax
    shrl    $2, %eax
    testl   %eax, %eax
    jz      .Laddz_scalar

.Laddz_vec:
    vmovupd (%rdx), %ymm0
    vmovupd (%r8),  %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $32, %r8
    decl    %eax
    jnz     .Laddz_vec

.Laddz_scalar:
    movl    %ebx, %edx
    andl    $3, %edx
    testl   %edx, %edx
    jz      .Lloop3_setup
    movl    %edx, %esi
.Laddz_scalar_loop:
    vmovsd  (%rdx), %xmm0
    vmovsd  (%r8),  %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %r8
    decl    %esi
    jnz     .Laddz_scalar_loop

    /* ================================================================
     * Loop 3: w += alpha * A * x
     * ================================================================ */
.Lloop3_setup:
    movq    %rbp, %r13              /* w base (was in RBP) */
    /* x still in R14 */
    vmovsd  (%rsp), %xmm2           /* load alpha */

    xorq    %rcx, %rcx              /* i = 0 */
    movq    %r12, %r10              /* row_ptr = A */

.Louter3:
    vxorpd  %ymm0, %ymm0, %ymm0     /* clear accumulator */

    movq    %r10, %rdx              /* a_ptr = row_ptr */
    movq    %r14, %r8               /* x_ptr = x */

    movl    %ebx, %eax
    shrl    $2, %eax                /* n_vec */
    testl   %eax, %eax
    jz      .Lscalar3

.Lvec3:
    vmovupd (%rdx), %ymm2           /* load 4 A */
    vmovupd (%r8),  %ymm3           /* load 4 x */
    vmulpd  %ymm3, %ymm2, %ymm2     /* A * x */
    vaddpd  %ymm2, %ymm0, %ymm0     /* accumulate */
    addq    $32, %rdx
    addq    $32, %r8
    decl    %eax
    jnz     .Lvec3

    /* Horizontal reduction of YMM0 -> XMM0 (sum of 4 doubles) */
    vhaddpd %ymm0, %ymm0, %ymm0     /* each 128-bit lane: [a1+a0, a3+a2] */
    vhaddpd %xmm0, %xmm0, %xmm0     /* low 64 bits = total sum */

.Lscalar3:
    movl    %ebx, %edx
    andl    $3, %edx
    testl   %edx, %edx
    jz      .Lreduction_done
    movl    %edx, %esi
.Lscalar3_loop:
    vmovsd  (%rdx), %xmm1           /* A[i,j] */
    vmovsd  (%r8),  %xmm3           /* x[j] */
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %r8
    decl    %esi
    jnz     .Lscalar3_loop

.Lreduction_done:
    vmulsd  %xmm2, %xmm0, %xmm0     /* multiply by alpha */
    vmovsd  (%r13,%rcx,8), %xmm1    /* load w[i] */
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rcx,8)    /* store w[i] */

    incq    %rcx
    addq    %r11, %r10              /* row_ptr += n*8 */
    cmpq    %rbx, %rcx
    jl      .Louter3

    /* ---- Epilogue ---- */
    addq    $16, %rsp               /* remove alpha/beta slots */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
