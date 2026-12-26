/* axpy.S — void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 (Linux): n in %rdi, a in %xmm0, x in %rsi, y in %rdx.
 * Computes y[i] += a * x[i] for i in [0, n), in place, without calling
 * any external function.  Uses AVX (256-bit) for the main loop with
 * unaligned accesses (no alignment of x/y is assumed), 128-bit and
 * scalar AVX ops for the remainder so no out-of-bounds reads occur.
 */

    .text
    .p2align 4
    .globl  axpy
    .type   axpy, @function
axpy:
    /* Broadcast scalar a into all four lanes of a ymm register.
       The low xmm view of %ymm0 also holds (a, a) for the 2-wide tail. */
    vbroadcastsd    %xmm0, %ymm0

    movq            %rdi, %rax          /* rax = remaining count            */

    /* ---- main loop: process 4 doubles per iteration ---- */
    cmpq            $4, %rax
    jb              .Ltail2
.Lloop4:
    vmovupd         (%rsi), %ymm1       /* load x[i..i+3]                   */
    vmulpd          %ymm0, %ymm1, %ymm1 /* a * x                            */
    vaddpd          (%rdx), %ymm1, %ymm1/* += y                             */
    vmovupd         %ymm1, (%rdx)       /* store y[i..i+3]                  */
    addq            $32, %rsi
    addq            $32, %rdx
    subq            $4, %rax
    cmpq            $4, %rax
    jae             .Lloop4

    /* ---- tail: 2 doubles ---- */
.Ltail2:
    cmpq            $2, %rax
    jb              .Ltail1
    vmovupd         (%rsi), %xmm1
    vmulpd          %xmm0, %xmm1, %xmm1
    vaddpd          (%rdx), %xmm1, %xmm1
    vmovupd         %xmm1, (%rdx)
    addq            $16, %rsi
    addq            $16, %rdx
    subq            $2, %rax

    /* ---- tail: single doubles ---- */
.Ltail1:
    testq           %rax, %rax
    jz              .Ldone
.Lloop1:
    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vaddsd          (%rdx), %xmm1, %xmm1
    vmovsd          %xmm1, (%rdx)
    addq            $8, %rsi
    addq            $8, %rdx
    subq            $1, %rax
    jnz             .Lloop1

.Ldone:
    vzeroupper                          /* avoid AVX<->SSE transition cost  */
    ret
.Lend_axpy:
    .size   axpy, .Lend_axpy - axpy

    .section .note.GNU-stack,"",@progbits
