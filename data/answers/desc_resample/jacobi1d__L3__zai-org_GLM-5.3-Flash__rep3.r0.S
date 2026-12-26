/* jacobi1d - 1D Jacobi stencil, 3-point, two sweeps per time step.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Uses AVX/SSE2 only (no AVX-512).
 */

    .text

    .section .rodata
    .align 32
.Lone_third:
    .quad 0x3FD5555555555555        /* double 1.0/3.0 */

    .section .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx                 /* tsteps counter      */
    mov  %rsi, %r12                 /* n                   */
    mov  %rdx, %r13                 /* A                   */
    mov  %rcx, %r14                 /* B                   */
    lea  .Lone_third(%rip), %r15    /* &1.0/3.0 constant   */

.Ltloop:
    /* ---------------- Pass 1: B[j] = (A[j-1]+A[j]+A[j+1])/3, j=1..n-2 ------- */
    mov  %r13, %r8                  /* src = A */
    mov  %r14, %r9                  /* dst = B */

    lea  -2(%r12), %r10             /* m = n - 2 (interior element count) */
    mov  %r10, %r11
    shr  $2, %r11                   /* full 4-wide vector blocks */
    vmovddup (%r15), %ymm3          /* ymm3 = {1/3,1/3,1/3,1/3} */
    lea  8(%r8), %rax               /* rax -> &src[1] */
    lea  8(%r9), %rdx               /* rdx -> &dst[1] */
    test %r11, %r11
    je   .Ls1

.Lv1:
    vmovupd -8(%rax), %ymm0         /* src[j-1 .. j+2] */
    vmovupd  (%rax), %ymm1          /* src[j   .. j+3] */
    vmovupd  8(%rax), %ymm2         /* src[j+1 .. j+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0     /* * 1/3 */
    vmovupd %ymm0, (%rdx)
    add     $32, %rax
    add     $32, %rdx
    dec     %r11
    jnz     .Lv1

.Ls1:
    /* scalar remainder: elements j = 4*vm+1 .. n-2 */
    mov  %r10, %r11
    and  $3, %r11
    test %r11, %r11
    je   .Lpass2

.Lsc1:
    movsd  -8(%rax), %xmm0          /* src[j-1] */
    movsd   (%rax), %xmm1           /* src[j]   */
    addsd   %xmm1, %xmm0
    movsd   8(%rax), %xmm1          /* src[j+1] */
    addsd   %xmm1, %xmm0
    mulsd   (%r15), %xmm0           /* * 1/3 */
    movsd   %xmm0, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %r11
    jnz     .Lsc1

.Lpass2:
    /* ---------------- Pass 2: A[j] = (B[j-1]+B[j]+B[j+1])/3, j=1..n-2 ------- */
    mov  %r14, %r8                  /* src = B */
    mov  %r13, %r9                  /* dst = A */

    lea  -2(%r12), %r10
    mov  %r10, %r11
    shr  $2, %r11
    vmovddup (%r15), %ymm3
    lea  8(%r8), %rax
    lea  8(%r9), %rdx
    test %r11, %r11
    je   .Ls2

.Lv2:
    vmovupd -8(%rax), %ymm0
    vmovupd  (%rax), %ymm1
    vmovupd  8(%rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    add     $32, %rax
    add     $32, %rdx
    dec     %r11
    jnz     .Lv2

.Ls2:
    mov  %r10, %r11
    and  $3, %r11
    test %r11, %r11
    je   .Lnext_t

.Lsc2:
    movsd  -8(%rax), %xmm0
    movsd   (%rax), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rax), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   (%r15), %xmm0
    movsd   %xmm0, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %r11
    jnz     .Lsc2

.Lnext_t:
    dec  %rbx
    jnz  .Ltloop

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size jacobi1d, .-jacobi1d
