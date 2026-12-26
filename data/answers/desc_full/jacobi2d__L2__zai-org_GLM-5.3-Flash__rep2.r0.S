/* jacobi2d.S — 5-point Jacobi stencil, 2 half-steps per tstep:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 * for 1 <= i,j <= n-2.  Borders of both arrays are left untouched.
 *
 * GNU assembler, AT&T syntax, System V x86-64, AVX (no AVX-512, no calls).
 */
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

/* SWEEP src, dst : one full sweep
 *   dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1]
 *                    + src[i-1][j] + src[i+1][j])   for 1 <= i,j <= n-2
 * Uses: r8 = src row i-1, r9 = src row i, r10 = src row i+1, r11 = dst row i.
 *       rsi = interior row count, rax = last interior column (byte offset),
 *       rdi = vector limit, rcx = current column (bytes), rbp = row stride.
 * Uses ymm0..ymm5, xmm0-xmm4.  'src' and 'dst' are register operands. */
.macro SWEEP src, dst
    mov     %r12, %rbp
    sal     $3, %rbp                     /* rbp = n*8 : row stride in bytes */
    mov     \src, %r8                    /* r8 = &src[0][0]   (row i-1) */
    lea     (\src,%rbp), %r9             /* r9 = &src[1][0]   (row i)   */
    lea     (\src,%rbp,2), %r10          /* r10 = &src[2][0]  (row i+1) */
    lea     (\dst,%rbp), %r11            /* r11 = &dst[1][0]  (dst row) */
    mov     %r12, %rax
    sub     $2, %rax                     /* rax = m = n-2 */
    mov     %rax, %rdi
    sal     $3, %rdi
    sub     $24, %rdi                    /* rdi = (m-3)*8 : last 4-wide chunk */
    sal     $3, %rax                     /* rax = m*8 : last interior column */
    mov     %r12, %rsi
    sub     $2, %rsi                     /* rsi = number of interior rows  */

.Lrow\@:
    mov     $8, %rcx                     /* j = 1 (byte offset) */
    vmovupd (%r9), %ymm1                 /* left neighbours for j = 1 */
.Lvec\@:
    cmp     %rdi, %rcx                   /* full 4-double block? */
    jg      .Ltail\@
    vmovupd (%r9,%rcx), %ymm0            /* center  src[i][j .. j+3]   */
    vmovupd 8(%r9,%rcx), %ymm2           /* right   src[i][j+1 .. j+4] */
    vaddpd  %ymm1, %ymm0, %ymm0          /* + left (carried over) */
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r8,%rcx), %ymm3            /* up      src[i-1][j .. j+3] */
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd (%r10,%rcx), %ymm4           /* down    src[i+1][j .. j+3] */
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0          /* * 0.2 */
    vmovupd %ymm0, (%r11,%rcx)           /* dst[i][j .. j+3] */
    vmovaps %ymm0, %ymm1                 /* this center is next left */
    add     $32, %rcx
    cmp     %rdi, %rcx
    jle     .Lvec\@
.Ltail\@:
    cmp     %rax, %rcx
    jg      .Ltailend\@                  /* scalar remainder, 1..3 elems */
.Lsc\@:
    vmovsd  (%r9,%rcx), %xmm0            /* center */
    vmovsd  -8(%r9,%rcx), %xmm1          /* left   */
    vmovsd  8(%r9,%rcx), %xmm2           /* right  */
    vmovsd  (%r8,%rcx), %xmm3            /* up     */
    vmovsd  (%r10,%rcx), %xmm4           /* down   */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0          /* * 0.2 */
    vmovsd  %xmm0, (%r11,%rcx)
    add     $8, %rcx
    cmp     %rax, %rcx
    jle     .Lsc\@
.Ltailend\@:
    add     %rbp, %r8                    /* advance all row pointers */
    add     %rbp, %r9
    add     %rbp, %r10
    add     %rbp, %r11
    dec     %rsi
    jnz     .Lrow\@
.endm

    .p2align 4
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15                         /* keeps %rsp 16-byte aligned */
    mov     %rdi, %rbx                   /* tsteps */
    mov     %rsi, %r12                   /* n */
    mov     %rdx, %r13                   /* A */
    mov     %rcx, %r14                   /* B */
    vbroadcastsd .LC0(%rip), %ymm5       /* ymm5 = {0.2 x 4} */
    test    %rbx, %rbx
    jle     .Ldone

.Lstep:
    SWEEP   %r13, %r14                   /* B <- stencil(A) */
    SWEEP   %r14, %r13                   /* A <- stencil(B) */
    dec     %rbx
    jnz     .Lstep

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    xor     %eax, %eax
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
