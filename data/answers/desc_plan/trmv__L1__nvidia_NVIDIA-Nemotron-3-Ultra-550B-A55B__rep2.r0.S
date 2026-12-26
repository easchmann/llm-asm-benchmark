.text
.globl trmv
.type trmv, @function

trmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = L (base) */
    movq    %rdx, %r14        /* r14 = x (base) */
    movq    %rcx, %r15        /* r15 = y (base) */

    /* Initialize outer loop variables */
    xorq    %rbx, %rbx        /* rbx = i = 0 */
    movq    %r13, %r10        /* r10 = row_ptr_base = L */
    movq    %r15, %r8         /* r8  = y_ptr = y */
    movq    %r12, %r11        /* r11 = n_times_8 = n */
    salq    $3, %r11          /* r11 *= 8 (byte stride between rows) */

.Louter:
    /* Check outer loop condition: i < n */
    cmpq    %r12, %rbx
    jge     .Lend

    /* Compute row_end = row_ptr_base + (i+1)*8 */
    leaq    8(%r10, %rbx, 8), %r9   /* r9 = row_end */
    /* Compute row_end_minus_32 = row_end - 32 for vector loop bound */
    movq    %r9, %rdx
    subq    $32, %rdx               /* rdx = row_end_minus_32 */

    /* Initialize inner loop pointers and accumulator */
    movq    %r10, %rax              /* rax = row_ptr = row_ptr_base */
    movq    %r14, %rcx              /* rcx = x_ptr = x */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = accumulator = 0 */

.Lvec:
    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    /* Condition: row_ptr <= row_end_minus_32 */
    cmpq    %rdx, %rax
    jg      .Lscalar

    vmovupd (%rax), %ymm1           /* load 4 doubles from L */
    vmovupd (%rcx), %ymm2           /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm1, %ymm1     /* ymm1 = L * x */
    vaddpd  %ymm1, %ymm0, %ymm0     /* ymm0 += ymm1 */
    addq    $32, %rax               /* row_ptr += 32 */
    addq    $32, %rcx               /* x_ptr   += 32 */
    jmp     .Lvec

.Lscalar:
    /* Scalar remainder loop: process 1 double (8 bytes) per iteration */
    /* Condition: row_ptr < row_end */
    cmpq    %r9, %rax
    jge     .Lstore

    vmovsd  (%rax), %xmm1           /* load L element */
    vmovsd  (%rcx), %xmm2           /* load x element */
    vmulsd  %xmm2, %xmm1, %xmm1     /* xmm1 = L * x */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 += xmm1 (low 64 bits of ymm0) */
    addq    $8, %rax                /* row_ptr += 8 */
    addq    $8, %rcx                /* x_ptr   += 8 */
    jmp     .Lscalar

.Lstore:
    /* Horizontal reduction of ymm0 (4 doubles) to scalar in xmm0[63:0] */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits of ymm0 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = low + high */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[63:0] = sum of 4 elements */

    /* Store result to y[i] */
    vmovsd  %xmm0, (%r8)

    /* Advance outer loop */
    incq    %rbx                    /* i++ */
    addq    %r11, %r10              /* row_ptr_base += n*8 */
    addq    $8, %r8                 /* y_ptr += 8 */
    jmp     .Louter

.Lend:
    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
