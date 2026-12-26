    .text
    .globl  gesummv
    .type   gesummv, @function

/* void gesummv(long n, double alpha, double beta,
                const double *A, const double *B,
                double *tmp, const double *x, double *y)

   rdi  = n
   xmm0 = alpha
   xmm1 = beta
   rsi  = A
   rdx  = B
   rcx  = tmp   (scratch, unused)
   r8   = x
   r9   = y
*/

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovapd %xmm0, %xmm14               /* alpha */
    vmovapd %xmm1, %xmm15               /* beta  */

    movq    %rdi, %r10                  /* r10 = n */
    movq    %rdi, %r11
    shlq    $3, %r11                    /* r11 = n*8 : row stride in bytes */

    movq    %r10, %r12
    andq    $-4, %r12                   /* r12 = n & ~3 : vector element count */
    shlq    $3, %r12                    /* r12 = byte offset where tail begins */

    movq    %rsi, %r13                  /* r13 = &A[i][0] */
    movq    %rdx, %r14                  /* r14 = &B[i][0] */
    xorq    %r15, %r15                  /* r15 = i */

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2         /* acc A */
    vxorpd  %ymm3, %ymm3, %ymm3         /* acc B */
    xorq    %rbx, %rbx                  /* byte offset j*8 */

    cmpq    %r12, %rbx
    jge     .Ltail

.Lvec_loop:
    vmovupd (%r8,%rbx), %ymm4           /* x[j..j+3] */
    vmovupd (%r13,%rbx), %ymm5          /* A row */
    vmovupd (%r14,%rbx), %ymm6          /* B row */
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $32, %rbx
    cmpq    %r12, %rbx
    jl      .Lvec_loop

.Ltail:
    /* horizontal sum of ymm2 -> xmm2, ymm3 -> xmm3 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    /* scalar remainder: j from r12/8 to n-1, byte offset rbx .. n*8 */
    cmpq    %r11, %rbx
    jge     .Lrow_store

.Lscal_loop:
    vmovsd  (%r8,%rbx), %xmm4
    vmovsd  (%r13,%rbx), %xmm5
    vmovsd  (%r14,%rbx), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm3, %xmm3
    addq    $8, %rbx
    cmpq    %r11, %rbx
    jl      .Lscal_loop

.Lrow_store:
    vmulsd  %xmm14, %xmm2, %xmm2        /* alpha * (A.x) */
    vmulsd  %xmm15, %xmm3, %xmm3        /* beta  * (B.x) */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r15,8)

    addq    %r11, %r13                  /* next A row */
    addq    %r11, %r14                  /* next B row */
    incq    %r15
    cmpq    %r10, %r15
    jl      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
