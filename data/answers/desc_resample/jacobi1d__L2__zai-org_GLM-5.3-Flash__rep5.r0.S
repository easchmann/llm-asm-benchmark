/* ------------------------------------------------------------------ */
/* void jacobi1d(long tsteps, long n, double *A, double *B)            */
/*                                                                    */
/* 3-point Jacobi stencil.  Each timestep:                             */
/*   for i in [1, n-2]:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3           */
/*   for i in [1, n-2]:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3           */
/* Elements 0 and n-1 are never written (fixed boundaries).            */
/*                                                                    */
/* GNU assembler, AT&T syntax, System V x86-64, SSE2/AVX/AVX2 only.    */
/* ------------------------------------------------------------------ */

/* PHASE srcreg, dstreg:
 * Computes dst[i] = (src[i-1]+src[i]+src[i+1]) / 3 for i in [1, n-2].
 * Register inputs (set up once by caller):
 *   %rbp = m/4    where m = n-2 is interior length, floor(m/4) vector chunks
 *   %r14 = m % 4  scalar remainder count
 *   %r15 = 8*m4   byte offset of the first remainder element's i-1
 *   %ymm4 = {3.0, 3.0, 3.0, 3.0}
 * Clobbers: %rax, %rdx, %rcx, %xmm0-%xmm2, %ymm0-%ymm2.
 */
.macro PHASE srcreg, dstreg
    mov     \srcreg, %rax
    mov     \dstreg, %rdx
    mov     %rbp, %rcx
    test    %rbp, %rbp
    je      .Lscalar\@

.Lvector\@:
    vmovupd  (%rax), %ymm0          /* src[i-1 .. i+2] */
    vmovupd 8(%rax), %ymm1          /* src[i   .. i+3] */
    vmovupd 16(%rax), %ymm2         /* src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx)          /* dst[i .. i+3] */
    add     $32, %rax
    add     $32, %rdx
    sub     $1, %rcx
    jne     .Lvector\@

.Lscalar\@:
    mov     %r14, %rcx
    test    %rcx, %rcx
    je      .Ldone\@
    mov     \srcreg, %rax
    mov     \dstreg, %rdx
    add     %r15, %rax              /* src  + 8*m4  (rax -> src[i-1]) */
    add     %r15, %rdx              /* dst  + 8*m4  (store at 8(%rdx) -> dst[i]) */
.Lscalarloop\@:
    vmovsd   (%rax), %xmm0
    vmovsd  8(%rax), %xmm1
    vmovsd 16(%rax), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx)
    add     $8, %rax
    add     $8, %rdx
    sub     $1, %rcx
    jne     .Lscalarloop\@
.Ldone\@:
.endm

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r12              /* r12 = A */
    mov     %rcx, %r13              /* r13 = B */

    /* Interior length m = n - 2 (n >= 3 guaranteed). */
    lea     -2(%rsi), %rsi          /* rsi = m */
    mov     %rsi, %rax
    and     $-4, %rax               /* m4 = m & ~3 */
    shr     $2, %rax
    mov     %rax, %rbp              /* rbp = number of 4-wide vector chunks */
    mov     %rax, %r15
    shl     $3, %r15                /* r15 = 8*m4 (byte offset of remainder start) */
    mov     %rsi, %r14
    and     $3, %r14                /* r14 = m % 4 scalar remainder elements */

    /* ymm4 = 4 x 3.0 for the divisions (low xmm lane reused by scalar code). */
    vmovapd .Lthirds(%rip), %ymm4

    mov     %rdi, %rbx              /* rbx = tsteps */
.Ltimestep:
    PHASE   %r12, %r13              /* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
    PHASE   %r13, %r12              /* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
    sub     $1, %rbx
    jne     .Ltimestep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi1d, . - jacobi1d

    .section .rodata
    .align  32
.Lthirds:
    .double 3.0, 3.0, 3.0, 3.0
