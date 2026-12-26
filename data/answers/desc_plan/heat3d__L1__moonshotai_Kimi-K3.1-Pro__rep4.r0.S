        .macro  SWEEP src, dst
        leaq    (\src,%rbp), %rsi
        leaq    (\dst,%rbp), %rdi
        movq    %r8, %r13

.Li_loop\@:
        leaq    8(%rsi,%rbx), %r10
        leaq    8(%rdi,%rbx), %r11
        movq    %r8, %r9

.Lj_loop\@:
        movq    %r10, %rax
        movq    %r11, %rdx

        /* Vector end: row start plus 8*(m rounded down to a multiple of 4). */
        movq    %r8, %rcx
        andq    $-4, %rcx
        leaq    (%r10,%rcx,8), %rcx
        cmpq    %rcx, %rax
        jae     .Lscalar_setup\@

.Lvector_loop\@:
        vmovupd (%rax), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1

        /* i-direction contribution. */
        vmovupd (%rax,%rbp), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        subq    %rbp, %rax
        vaddpd  (%rax), %ymm2, %ymm2
        addq    %rbp, %rax
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm3

        /* j-direction contribution. */
        vmovupd (%rax,%rbx), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        subq    %rbx, %rax
        vaddpd  (%rax), %ymm2, %ymm2
        addq    %rbx, %rax
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3

        /* k-direction contribution. */
        vmovupd 8(%rax), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  -8(%rax), %ymm2, %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3

        vmovupd %ymm3, (%rdx)
        addq    $32, %rax
        addq    $32, %rdx
        cmpq    %rcx, %rax
        jb      .Lvector_loop\@

.Lscalar_setup\@:
        leaq    (%r10,%r8,8), %rcx
        cmpq    %rcx, %rax
        jae     .Lrow_done\@

.Lscalar_loop\@:
        vmovsd  (%rax), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%rax,%rbp), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        subq    %rbp, %rax
        vaddsd  (%rax), %xmm2, %xmm2
        addq    %rbp, %rax
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm3

        vmovsd  (%rax,%rbx), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        subq    %rbx, %rax
        vaddsd  (%rax), %xmm2, %xmm2
        addq    %rbx, %rax
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3

        vmovsd  8(%rax), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  -8(%rax), %xmm2, %xmm2
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3

        vmovsd  %xmm3, (%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        cmpq    %rcx, %rax
        jb      .Lscalar_loop\@

.Lrow_done\@:
        addq    %rbx, %r10
        addq    %rbx, %r11
        decq    %r9
        jne     .Lj_loop\@

        addq    %rbp, %rsi
        addq    %rbp, %rdi
        decq    %r13
        jne     .Li_loop\@
        .endm

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* remaining timesteps */
        movq    %rdx, %r14              /* original A */
        movq    %rcx, %r15              /* original B */

        leaq    0(,%rsi,8), %rbx        /* j stride: 8*n */
        movq    %rsi, %rbp
        imulq   %rsi, %rbp
        salq    $3, %rbp                /* i stride: 8*n*n */
        leaq    -2(%rsi), %r8           /* interior width m = n-2 */

        vbroadcastsd .LC_eighth(%rip), %ymm4

.Ltimestep_loop:
        SWEEP   %r14, %r15              /* A -> B */
        SWEEP   %r15, %r14              /* B -> A */

        decq    %r12
        jne     .Ltimestep_loop

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 3
.LC_eighth:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
