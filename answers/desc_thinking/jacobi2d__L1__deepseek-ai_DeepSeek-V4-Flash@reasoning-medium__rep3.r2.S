    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro JACOBI_PASS src, dst
    /* dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]+src[i+1][j]+src[i-1][j]) */
    movq %rbx, %rcx
    imulq %r12, %rcx                /* i * n */
    leaq (%\src,%rcx,8), %r8        /* row i of src */
    leaq (%\dst,%rcx,8), %r9        /* row i of dst */

    movq $1, %r10                   /* j = 1 */
    movq %r12, %r11
    subq $2, %r11                   /* M = n-2 */
    movq %r11, %rax
    shrq $2, %rax                   /* number of 4-wide vectors */
    movq %rax, %rcx
    testq %rcx, %rcx
    jz .Lscalar_\@

.Lvector_\@:
    leaq -8(%r8,%r10,8), %rax
    vmovupd (%rax), %ymm0           /* src[i][j-1 .. j+2] */
    leaq (%r8,%r10,8), %rax
    vmovupd (%rax), %ymm1           /* src[i][j .. j+3] */
    leaq 8(%r8,%r10,8), %rax
    vmovupd (%rax), %ymm2           /* src[i][j+1 .. j+4] */
    leaq (%r8,%r10,8), %rax
    subq %rbp, %rax
    vmovupd (%rax), %ymm3           /* src[i-1][j .. j+3] */
    leaq (%r8,%r10,8), %rax
    addq %rbp, %rax
    vmovupd (%rax), %ymm4           /* src[i+1][j .. j+3] */

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    leaq (%r9,%r10,8), %rax
    vmovupd %ymm0, (%rax)

    addq $4, %r10
    decq %rcx
    jnz .Lvector_\@

.Lscalar_\@:
    cmpq %r11, %r10
    jg .Lrow_done_\@

    leaq (%r8,%r10,8), %rax
    vmovsd (%rax), %xmm0
    leaq -8(%r8,%r10,8), %rax
    vmovsd (%rax), %xmm1
    leaq 8(%r8,%r10,8), %rax
    vmovsd (%rax), %xmm2
    leaq (%r8,%r10,8), %rax
    subq %rbp, %rax
    vmovsd (%rax), %xmm3
    leaq (%r8,%r10,8), %rax
    addq %rbp, %rax
    vmovsd (%rax), %xmm4

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    mulsd %xmm15, %xmm0

    leaq (%r9,%r10,8), %rax
    vmovsd %xmm0, (%rax)

    incq %r10
    jmp .Lscalar_\@

.Lrow_done_\@:
.endm

jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    leaq .Lc05(%rip), %rax
    vmovsd (%rax), %xmm15
    vbroadcastsd (%rax), %ymm15

    movq %rdi, %r15      /* tsteps */
    movq %rsi, %r12      /* n */
    movq %rdx, %r13      /* A */
    movq %rcx, %r14      /* B */

    movq %r12, %rbp      /* row stride in bytes = n * 8 */
    shlq $3, %rbp

    leaq -1(%r12), %rdx  /* row loop bound: i < n-1 */

.Ltsteps_loop:
    /* B = 0.2 * stencil(A) */
    movq $1, %rbx
.Lpass1_row:
    cmpq %rdx, %rbx
    jge .Lpass1_done
    JACOBI_PASS r13, r14
    incq %rbx
    jmp .Lpass1_row
.Lpass1_done:

    /* A = 0.2 * stencil(B) */
    movq $1, %rbx
.Lpass2_row:
    cmpq %rdx, %rbx
    jge .Lpass2_done
    JACOBI_PASS r14, r13
    incq %rbx
    jmp .Lpass2_row
.Lpass2_done:

    decq %r15
    jnz .Ltsteps_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc05:
    .double 0.2
