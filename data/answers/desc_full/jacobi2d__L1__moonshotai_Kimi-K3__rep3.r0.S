/* jacobi2d - 2D, 5-point Jacobi stencil, x86-64 System V, AVX/AVX2
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Row-major n x n matrices of double.  Only interior points
 * (1 <= i,j <= n-2) are written; borders stay untouched.
 */

    .section .rodata
    .p2align 3
.LCstencil:
    .double 0.2

    .text

/* One complete sweep over the interior:
 *   dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
 *                      + src[i-1][j] + src[i+1][j])
 * Uses: rbx=i, rax=j, r11=src row i, r13=src row i-1,
 *       r15=src row i+1, r12=dst row i.
 */
.macro SWEEP src, dst
    lea     (\src,%r9), %r11        /* r11 = &src[1][0] */
    lea     (\dst,%r9), %r12        /* r12 = &dst[1][0] */
    mov     $1, %rbx                /* i = 1 */
1:                                  /* ---- row loop ---- */
    mov     %r11, %r13
    sub     %r9, %r13               /* r13 = &src[i-1][0] */
    lea     (%r11,%r9), %r15        /* r15 = &src[i+1][0] */
    mov     $1, %rax                /* j = 1 */
    cmp     %r14, %rax              /* vector work if j < n-4 */
    jge     3f
2:                                  /* ---- 4-wide vector loop ---- */
    vmovupd (%r11,%rax,8), %ymm0    /* src[i][j..j+3] */
    vaddpd  -8(%r11,%rax,8), %ymm0, %ymm0   /* + src[i][j-1..j+2] */
    vaddpd  8(%r11,%rax,8), %ymm0, %ymm0    /* + src[i][j+1..j+4] */
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0     /* + src[i-1][..] */
    vaddpd  (%r15,%rax,8), %ymm0, %ymm0     /* + src[i+1][..] */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2 */
    vmovupd %ymm0, (%r12,%rax,8)    /* dst[i][j..j+3] */
    add     $4, %rax
    cmp     %r14, %rax
    jl      2b
3:                                  /* ---- scalar remainder ---- */
    cmp     %r8, %rax               /* while j <= n-2 */
    jge     5f
4:
    vmovsd  (%r11,%rax,8), %xmm0
    vaddsd  -8(%r11,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r11,%rax,8), %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)
    inc     %rax
    cmp     %r8, %rax
    jl      4b
5:
    inc     %rbx
    add     %r9, %r11               /* advance one row */
    add     %r9, %r12
    cmp     %r8, %rbx               /* while i <= n-2 */
    jl      1b
.endm

    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd .LCstencil(%rip), %ymm15 /* ymm15 = {0.2,0.2,0.2,0.2} */
    mov     %rsi, %r9
    shl     $3, %r9                 /* r9  = row stride in bytes = 8*n */
    lea     -1(%rsi), %r8           /* r8  = n-1 (scalar bound) */
    lea     -4(%rsi), %r14          /* r14 = n-4 (vector bound) */

.Ltloop:
    SWEEP   %rdx, %rcx              /* B <- 0.2 * stencil(A) */
    SWEEP   %rcx, %rdx              /* A <- 0.2 * stencil(B) */
    dec     %rdi
    jnz     .Ltloop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
