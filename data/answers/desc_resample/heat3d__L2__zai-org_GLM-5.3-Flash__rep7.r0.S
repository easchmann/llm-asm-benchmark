/* heat3d.s -- 3-D heat equation stencil, GNU assembler, AT&T syntax
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A[(i*n+j)*n+k] layout. Two half-steps per time step:
 *   B = stencil(A)  then  A = stencil(B), i.e. the pair (src,dst) alternates.
 * Only interior points 1 <= i,j,k <= n-2 are written.
 *
 * Per point:  dst = 0.25*mid + 0.125*(sum of 6 neighbours)
 * which equals mid + 0.125*(D_i + D_j + D_k) since 1 - 6*0.125 = 0.25.
 * Inner k loop is vectorised with AVX (4 doubles) plus a scalar tail.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align 16
.Lc125: .double 0.125
.Lc25:  .double 0.25

    .text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rsi, %r9
    shlq    $3, %r9                 /* r9  = 8n     (j stride, bytes)  */
    movq    %r9, %r11
    imulq   %rsi, %r11              /* r11 = 8n^2   (i stride, bytes)  */
    movq    %r9,  %r8
    negq    %r8                     /* r8  = -8n                       */
    movq    %r11, %r15
    negq    %r15                    /* r15 = -8n^2                     */
    movq    %rsi, %r14
    subq    $1, %r14                /* r14 = n-2 (elements per row)    */

    vbroadcastsd .Lc125(%rip), %ymm10  /* all lanes 0.125 */
    vbroadcastsd .Lc25(%rip),  %ymm11  /* all lanes 0.25  */

    movq    %rdx, %r12              /* r12 = src = A */
    movq    %rcx, %r13              /* r13 = dst = B */
    leaq    (%rdi,%rdi,1), %rbp     /* rbp = 2*tsteps passes */

.Lpass:
    /* (rax,rdx) = (src,dst) pointers at element (1,1,1) */
    leaq    (%r12,%r11,1), %rax
    addq    %r9, %rax
    addq    $8, %rax
    leaq    (%r13,%r11,1), %rdx
    addq    %r9, %rdx
    addq    $8, %rdx
    movq    %r14, %rbx              /* i loop counter = n-2 */
.Li:
    movq    %r14, %rsi              /* j loop counter = n-2 */
.Lj:
    movq    %r14, %rcx              /* k element count = n-2 */
    .p2align 4
.Lv:
    cmpq    $4, %rcx
    jl      .Lt
    /* ---- vector body: 4 doubles ---- */
    vmovupd (%rax), %ymm5           /* mid        */
    vmovupd (%rax,%r11,1), %ymm0    /* A(i+1,j,k) */
    vmovupd (%rax,%r15,1), %ymm1    /* A(i-1,j,k) */
    vaddpd  %ymm1, %ymm0, %ymm0     /* up_i + dn_i  */
    vmovupd (%rax,%r9,1),  %ymm2    /* A(i,j+1,k) */
    vmovupd (%rax,%r8,1),  %ymm3    /* A(i,j-1,k) */
    vaddpd  %ymm2, %ymm3, %ymm3     /* up_j + dn_j  */
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd 8(%rax), %ymm4          /* A(i,j,k+1) */
    vmovupd -8(%rax), %ymm6         /* A(i,j,k-1) */
    vaddpd  %ymm4, %ymm6, %ymm6     /* up_k + dn_k  */
    vaddpd  %ymm6, %ymm0, %ymm0     /* sum of 6 neighbours */
    vmulpd  %ymm10, %ymm0, %ymm0    /* * 0.125 */
    vmulpd  %ymm11, %ymm5, %ymm5    /* mid * 0.25 */
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)           /* store into dst */
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jge     .Lv
.Lt:
    testq   %rcx, %rcx
    jz      .Lrowdone
    .p2align 4
.Ls:
    /* ---- scalar tail: 1 double ---- */
    vmovsd  (%rax), %xmm5
    vmovsd  (%rax,%r11,1), %xmm0
    vmovsd  (%rax,%r15,1), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%r9,1),  %xmm2
    vmovsd  (%rax,%r8,1),  %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  8(%rax), %xmm4
    vmovsd  -8(%rax), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ls
.Lrowdone:
    /* advance to next j line: +n elements */
    addq    %r9, %rax
    addq    %r9, %rdx
    decq    %rsi
    jnz     .Lj
    /* end of i row: net advance to (i+1, 1) is +2n elements */
    addq    %r9, %rax
    addq    %r9, %rax
    addq    %r9, %rdx
    addq    %r9, %rdx
    decq    %rbx
    jnz     .Li
    /* swap src and dst for the second half step */
    movq    %r12, %r10
    movq    %r13, %r12
    movq    %r10, %r13
    decq    %rbp
    jnz     .Lpass

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
