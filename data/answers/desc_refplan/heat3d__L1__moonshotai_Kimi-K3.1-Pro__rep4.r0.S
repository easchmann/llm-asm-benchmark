        .text
        .p2align 4
        .globl heat3d
        .type heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Two half-steps per time step. */
        addq    %rdi, %rdi

        /* r15 = 8*n*n, the size in bytes of one i-plane. */
        movq    %rsi, %r15
        imulq   %rsi, %r15
        shlq    $3, %r15

        vmovapd .Lscale(%rip), %ymm15

.Lhalf_step:
        movq    $1, %r8                 /* i = 1 */

.Li_loop:
        movq    $1, %r9                 /* j = 1 */

.Lj_loop:
        /* Byte offset of element (i,j,0): i*r15 + 8*j*n. */
        movq    %r8, %rax
        imulq   %r15, %rax
        movq    %r9, %r10
        imulq   %rsi, %r10
        shlq    $3, %r10
        addq    %r10, %rax

        leaq    (%rcx,%rax), %r14       /* destination line */
        addq    %rdx, %rax              /* source centre line */

        movq    %rax, %rbx
        subq    %r15, %rbx              /* line (i-1,j) */
        movq    %rax, %rbp
        addq    %r15, %rbp              /* line (i+1,j) */

        movq    %rsi, %r10
        shlq    $3, %r10                /* 8*n */
        movq    %rax, %r12
        subq    %r10, %r12              /* line (i,j-1) */
        movq    %rax, %r13
        addq    %r10, %r13              /* line (i,j+1) */

        movq    $1, %r10                /* k = 1 */

        /* Vector end: 1 + ((n-2) & -4). */
        movq    %rsi, %r11
        subq    $2, %r11
        andq    $-4, %r11
        incq    %r11

        cmpq    %r11, %r10
        jge     .Lscalar_prepare

.Lvector_loop:
        vmovupd (%rax,%r10,8), %ymm0     /* centre */
        vaddpd  %ymm0, %ymm0, %ymm1      /* 2*centre */

        /* d_i = A[i+1] - 2*centre + A[i-1]. */
        vmovupd (%rbp,%r10,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd (%rbx,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        /* d_j = A[j+1] - 2*centre + A[j-1]. */
        vmovupd (%r13,%r10,8), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r12,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        /* d_k = A[k+1] - 2*centre + A[k-1]. */
        vmovupd 8(%rax,%r10,8), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vmovupd -8(%rax,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4

        /* centre + 0.125*d_i + 0.125*d_j + 0.125*d_k */
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd %ymm0, (%r14,%r10,8)

        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .Lvector_loop

.Lscalar_prepare:
        /* The vector end is no longer needed; use r11 for n-1. */
        leaq    -1(%rsi), %r11
        cmpq    %r11, %r10
        jge     .Lrow_done

.Lscalar_loop:
        vmovsd  (%rax,%r10,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%rbp,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%rbx,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        vmovsd  (%r13,%r10,8), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%r12,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        vmovsd  8(%rax,%r10,8), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vmovsd  -8(%rax,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4

        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        vmovsd  %xmm0, (%r14,%r10,8)

        incq    %r10
        cmpq    %r11, %r10
        jl      .Lscalar_loop

.Lrow_done:
        incq    %r9
        cmpq    %r11, %r9
        jl      .Lj_loop

        incq    %r8
        cmpq    %r11, %r8
        jl      .Li_loop

        /* Exchange source and destination for the next half-step. */
        xchgq   %rdx, %rcx
        decq    %rdi
        jne     .Lhalf_step

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size heat3d, .-heat3d

        .section .rodata
        .p2align 5
.Lscale:
        .double 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
