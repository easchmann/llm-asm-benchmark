        .section .rodata
        .p2align 3
.LC_heat3d_eighth:
        .double 0.125

        .text
        .globl heat3d
        .type heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Two half-steps per time step. */
        addq    %rdi, %rdi

        /* r15 = 8*n*n, the byte size of one i-plane. */
        movq    %rsi, %r15
        imulq   %rsi, %r15
        shlq    $3, %r15

        vbroadcastsd .LC_heat3d_eighth(%rip), %ymm15

.Lhalf_step:
        movq    $1, %r8                  /* i = 1 */

.Li_loop:
        leaq    -1(%rsi), %r10
        cmpq    %r10, %r8
        jge     .Lhalf_step_done         /* i >= n-1 */

        movq    $1, %r9                  /* j = 1 */

.Lj_loop:
        leaq    -1(%rsi), %r10
        cmpq    %r10, %r9
        jge     .Lnext_i                 /* j >= n-1 */

        /* Byte offset of element (i,j,0). */
        movq    %r8, %r10
        imulq   %rsi, %r10
        addq    %r9, %r10
        imulq   %rsi, %r10
        shlq    $3, %r10

        leaq    (%rdx,%r10), %rax        /* source line (i,j,0) */
        leaq    (%rcx,%r10), %r14        /* destination line */

        movq    %rax, %rbx
        subq    %r15, %rbx               /* line (i-1,j,0) */
        movq    %rax, %rbp
        addq    %r15, %rbp               /* line (i+1,j,0) */

        movq    %rsi, %r11
        shlq    $3, %r11                 /* 8*n */
        movq    %rax, %r12
        subq    %r11, %r12               /* line (i,j-1,0) */
        movq    %rax, %r13
        addq    %r11, %r13               /* line (i,j+1,0) */

        /* Vector loop bound: 1 + ((n-2) & -4). */
        movq    %rsi, %r11
        subq    $2, %r11
        andq    $-4, %r11
        addq    $1, %r11

        movq    $1, %r10                 /* k = 1 */

.Lk_vector:
        cmpq    %r11, %r10
        jge     .Lk_scalar_prepare

        /* ymm0 = centre, ymm1 = centre + centre. */
        vmovupd (%rax,%r10,8), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1

        /* Second difference along i. */
        vmovupd (%rbp,%r10,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd (%rbx,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        /* Second difference along j. */
        vmovupd (%r13,%r10,8), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r12,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        /* Second difference along k. */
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
        jmp     .Lk_vector

.Lk_scalar_prepare:
        leaq    -1(%rsi), %r11           /* scalar loop ends at n-1 */

.Lk_scalar:
        cmpq    %r11, %r10
        jge     .Lline_done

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
        jmp     .Lk_scalar

.Lline_done:
        incq    %r9
        jmp     .Lj_loop

.Lnext_i:
        incq    %r8
        jmp     .Li_loop

.Lhalf_step_done:
        xchgq   %rdx, %rcx               /* swap source and destination */
        decq    %rdi
        jnz     .Lhalf_step

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
