/* heat3d.S -- x86-64 System V implementation of the 7-point 3D heat stencil.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

    .section .rodata
    .align 32
.LC_neg2:
    .double -2.0, -2.0, -2.0, -2.0
.LC_eighth:
    .double 0.125, 0.125, 0.125, 0.125

    .text
    .globl  heat3d
    .type   heat3d, @function

/* Register use after setup:
 *   rdi = time step counter     rsi = -(row bytes)  = -(n*8)
 *   rdx = A                     rcx = B
 *   r8  = slab bytes  = n*n*8   r12 = -(slab bytes)
 *   r9  = row bytes   = n*8
 *   r13 = src slab cursor       r14 = dst slab cursor
 *   r15 = src line cursor       rbx = dst line cursor
 *   r11 = i counter             r10 = j counter
 *   rax = k counter             (%rsp) = interior extent (n-2)
 *
 * The stencil arithmetic is evaluated in the same association order as
 * the C source so the results match bit for bit.
 */

.macro STENCIL_PHASE SRC, DST
    /* Point cursors at element (1,1,1). */
    lea     (\SRC), %r13
    add     %r8, %r13
    add     %r9, %r13
    add     $8, %r13

    lea     (\DST), %r14
    add     %r8, %r14
    add     %r9, %r14
    add     $8, %r14

    mov     (%rsp), %r11                /* i = 1 .. n-2 */
.Li_loop\@:
    mov     %r13, %r15                  /* src cursor for (i,1,1) */
    mov     %r14, %rbx                  /* dst cursor for (i,1,1) */
    mov     (%rsp), %r10                /* j = 1 .. n-2 */

.Lj_loop\@:
    mov     (%rsp), %rax                /* k elements to produce = n-2 */

    .p2align 4
.Lvec_loop\@:
    cmp     $4, %rax
    jl      .Ltail_test\@

    vmovupd (%r15), %ymm3               /* center */
    vmulpd  .LC_neg2(%rip), %ymm3, %ymm4   /* -2*center */

    vmovupd (%r15,%r8), %ymm0           /* i+1 */
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd (%r15,%r12), %ymm5          /* i-1 */
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  .LC_eighth(%rip), %ymm0, %ymm0

    vmovupd (%r15,%r9), %ymm1           /* j+1 */
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd (%r15,%rsi), %ymm5          /* j-1 */
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  .LC_eighth(%rip), %ymm1, %ymm1

    vmovupd 8(%r15), %ymm2              /* k+1 */
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd -8(%r15), %ymm5             /* k-1 */
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  .LC_eighth(%rip), %ymm2, %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)

    add     $32, %r15
    add     $32, %rbx
    sub     $4, %rax
    jmp     .Lvec_loop\@

.Ltail_test\@:
    test    %rax, %rax
    je      .Lrow_done\@

    .p2align 4
.Ltail_loop\@:
    vmovsd  (%r15), %xmm3               /* center */
    vmulsd  .LC_neg2(%rip), %xmm3, %xmm4   /* -2*center */

    vmovsd  (%r15,%r8), %xmm0           /* i+1 */
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r15,%r12), %xmm5          /* i-1 */
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  .LC_eighth(%rip), %xmm0, %xmm0

    vmovsd  (%r15,%r9), %xmm1           /* j+1 */
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%r15,%rsi), %xmm5          /* j-1 */
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  .LC_eighth(%rip), %xmm1, %xmm1

    vmovsd  8(%r15), %xmm2              /* k+1 */
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  -8(%r15), %xmm5             /* k-1 */
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  .LC_eighth(%rip), %xmm2, %xmm2

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    add     $8, %r15
    add     $8, %rbx
    dec     %rax
    jne     .Ltail_loop\@

.Lrow_done\@:
    /* Cursor sits at (i,j,n-1); (i,j+1,1) is exactly 2 doubles ahead. */
    add     $16, %r15
    add     $16, %rbx
    dec     %r10
    jne     .Lj_loop\@

    add     %r8, %r13                   /* next i slab */
    add     %r8, %r14
    dec     %r11
    jne     .Li_loop\@
.endm

    .p2align 4
heat3d:
    test    %rdi, %rdi
    jle     .Ldone

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp

    /* Addressing constants. */
    mov     %rsi, %rax
    imul    %rsi, %rax                  /* n*n */
    shl     $3, %rax
    mov     %rax, %r8                   /* +slab bytes */
    neg     %rax
    mov     %rax, %r12                  /* -slab bytes */

    mov     %rsi, %r9
    shl     $3, %r9                     /* +row bytes */
    mov     %r9, %rsi
    neg     %rsi                        /* -row bytes */

    mov     %r9, %rax
    shr     $3, %rax                    /* n */
    sub     $2, %rax                    /* interior extent n-2 */
    mov     %rax, (%rsp)

    .p2align 4
.Ltime_loop:
    STENCIL_PHASE %rdx, %rcx            /* B <- stencil(A) */
    STENCIL_PHASE %rcx, %rdx            /* A <- stencil(B) */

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

    .size   heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
