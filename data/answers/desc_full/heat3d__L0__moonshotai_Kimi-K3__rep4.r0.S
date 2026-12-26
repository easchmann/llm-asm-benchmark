    .text
    .globl  heat3d
    .type   heat3d, @function

/* void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V arguments:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

.macro STENCIL_PHASE SRC, DST
    /* Current slabs start at (i,j,k) = (1,1,1). */
    lea     (\SRC), %r13
    add     %r8, %r13
    add     %r9, %r13
    add     $8, %r13

    lea     (\DST), %r14
    add     %r8, %r14
    add     %r9, %r14
    add     $8, %r14

    mov     (%rsp), %r11            /* i count = n - 2 */
.Li_loop\@:
    mov     %r13, %r15              /* source row pointer */
    mov     %r14, %rbx              /* destination row pointer */
    mov     (%rsp), %r10            /* j count = n - 2 */

.Lj_loop\@:
    mov     (%rsp), %rax            /* remaining k values = n - 2 */

.Lvector_loop\@:
    cmp     $2, %rax
    jl      .Lscalar_tail\@

    vmovupd (%r15), %xmm3           /* center values */
    vmovapd %xmm3, %xmm4
    vmulpd  .Lminus_two(%rip), %xmm4, %xmm4   /* -2*center */

    vmovupd (%r15,%r12), %xmm0      /* i - 1 */
    vaddpd  %xmm4, %xmm0, %xmm0
    vmovupd (%r15,%r8), %xmm5       /* i + 1 */
    vaddpd  %xmm5, %xmm0, %xmm0
    vmulpd  .Lone_eighth(%rip), %xmm0, %xmm0

    vmovupd (%r15,%rsi), %xmm1      /* j - 1 */
    vaddpd  %xmm4, %xmm1, %xmm1
    vmovupd (%r15,%r9), %xmm5       /* j + 1 */
    vaddpd  %xmm5, %xmm1, %xmm1
    vmulpd  .Lone_eighth(%rip), %xmm1, %xmm1

    vmovupd -8(%r15), %xmm2         /* k - 1 */
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovupd 8(%r15), %xmm5          /* k + 1 */
    vaddpd  %xmm5, %xmm2, %xmm2
    vmulpd  .Lone_eighth(%rip), %xmm2, %xmm2

    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vmovupd %xmm0, (%rbx)

    add     $16, %r15
    add     $16, %rbx
    sub     $2, %rax
    jmp     .Lvector_loop\@

.Lscalar_tail\@:
    test    %rax, %rax
    je      .Lrow_done\@

    vmovsd  (%r15), %xmm3           /* center */
    vmovsd  %xmm3, %xmm4
    vmulsd  .Lminus_two(%rip), %xmm4, %xmm4

    vmovsd  (%r15,%r12), %xmm0      /* i - 1 */
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r15,%r8), %xmm5       /* i + 1 */
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  .Lone_eighth(%rip), %xmm0, %xmm0

    vmovsd  (%r15,%rsi), %xmm1      /* j - 1 */
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%r15,%r9), %xmm5       /* j + 1 */
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  .Lone_eighth(%rip), %xmm1, %xmm1

    vmovsd  -8(%r15), %xmm2         /* k - 1 */
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  8(%r15), %xmm5          /* k + 1 */
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  .Lone_eighth(%rip), %xmm2, %xmm2

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    add     $8, %r15
    add     $8, %rbx

.Lrow_done\@:
    add     %r9, %r15
    add     %r9, %rbx
    dec     %r10
    jne     .Lj_loop\@

    add     %r8, %r13
    add     %r8, %r14
    dec     %r11
    jne     .Li_loop\@
.endm


heat3d:
    test    %rdi, %rdi
    jle     .Ldone

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp

    /* Precompute addressing constants. */
    mov     %rsi, %rax
    imul    %rsi, %rax              /* n*n */
    shl     $3, %rax
    mov     %rax, %r8               /* bytes per i-slab */
    neg     %rax
    mov     %rax, %r12              /* -bytes per i-slab */

    mov     %rsi, %r9
    shl     $3, %r9                 /* bytes per j-row */
    mov     %r9, %rsi
    neg     %rsi                    /* -bytes per j-row */

    mov     %r9, %rax
    shr     $3, %rax
    sub     $2, %rax                /* interior count n - 2 */
    mov     %rax, (%rsp)

.Ltime_loop:
    STENCIL_PHASE %rdx, %rcx        /* B <- stencil(A) */
    STENCIL_PHASE %rcx, %rdx        /* A <- stencil(B) */

    dec     %rdi
    jne     .Ltime_loop

    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret

.Ldone:
    ret

    .section .rodata
    .align 16
.Lminus_two:
    .double -2.0, -2.0
.Lone_eighth:
    .double 0.125, 0.125

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
