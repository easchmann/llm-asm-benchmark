    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    pushq   %rbp
    movq    %rsp, %rbp
    /* Keep three on stack for vdivsd */
    subq    $16, %rsp
    movsd   .LC0(%rip), %xmm15
    movsd   %xmm15, (%rsp)

    movq    %rdx, %r10          /* r10 = A */
    movq    %rcx, %r11          /* r11 = B */
    leaq    -2(%rsi), %r8       /* r8 = n-2 */

.L_tstep:
    /* Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 */
    movl    $1, %ecx
.L_p1:
    cmpq    %r8, %rcx
    jg      .L_p1_end
    vmovsd  -8(%r10,%rcx,8), %xmm0
    vaddsd  (%r10,%rcx,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rcx,8), %xmm0, %xmm0
    vdivsd  (%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_p1
.L_p1_end:

    /* Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 */
    movl    $1, %ecx
.L_p2:
    cmpq    %r8, %rcx
    jg      .L_p2_end
    vmovsd  -8(%r11,%rcx,8), %xmm0
    vaddsd  (%r11,%rcx,8), %xmm0, %xmm0
    vaddsd  8(%r11,%rcx,8), %xmm0, %xmm0
    vdivsd  (%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rcx,8)
    incq    %rcx
    jmp     .L_p2
.L_p2_end:

    decq    %rdi
    jg      .L_tstep

    /* Restore stack and return */
    movq    %rbp, %rsp
    popq    %rbp
    retq

    .section .rodata
    .align 8
.LC0:
    .double 3.0
