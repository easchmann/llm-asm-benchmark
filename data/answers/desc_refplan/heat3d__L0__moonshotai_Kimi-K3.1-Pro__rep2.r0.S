        .section .rodata
        .p2align 3
.Lheat3d_eighth:
        .double 0.125

        .text
        .p2align 4
        .globl heat3d
        .type heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Two half-steps per original time step.
        addq    %rdi, %rdi

        # r15 = 8*n*n, the byte distance between adjacent i-planes.
        movq    %rsi, %r15
        imulq   %rsi, %r15
        shlq    $3, %r15

        vbroadcastsd .Lheat3d_eighth(%rip), %ymm15

.Lheat3d_half_step:
        movq    $1, %r8                 # i = 1

.Lheat3d_i_loop:
        movq    $1, %r9                 # j = 1

.Lheat3d_j_loop:
        # Byte offset of element (i,j,0):
        #     i*(8*n*n) + j*(8*n).
        movq    %r8, %rax
        imulq   %r15, %rax
        movq    %r9, %r14
        imulq   %rsi, %r14
        shlq    $3, %r14
        addq    %r14, %rax

        # Source and destination line pointers.
        leaq    (%rcx,%rax), %r14
        addq    %rdx, %rax

        # Lines (i-1,j), (i+1,j), (i,j-1), and (i,j+1).
        movq    %rax, %rbx
        subq    %r15, %rbx
        movq    %rax, %rbp
        addq    %r15, %rbp

        movq    %rsi, %r11
        shlq    $3, %r11                # 8*n
        movq    %rax, %r12
        subq    %r11, %r12
        movq    %rax, %r13
        addq    %r11, %r13

        movq    $1, %r10                # k = 1

        # Vector end: 1 + ((n-2) & -4).
        movq    %rsi, %r11
        subq    $2, %r11
        andq    $-4, %r11
        incq    %r11

        cmpq    %r11, %r10
        jge     .Lheat3d_scalar_prepare

        .p2align 4
.Lheat3d_vector_loop:
        # ymm0 = centre, ymm1 = centre + centre.
        vmovupd (%rax,%r10,8), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1

        # 0.125 * (A(i+1,j,k) - 2*c + A(i-1,j,k)).
        vmovupd (%rbp,%r10,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd (%rbx,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2

        # Add the corresponding j-direction term.
        vmovupd (%r13,%r10,8), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r12,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2

        # Add the k-direction term, then add the centre last.
        vmovupd 8(%rax,%r10,8), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vmovupd -8(%rax,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2

        vmovupd %ymm2, (%r14,%r10,8)

        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .Lheat3d_vector_loop

.Lheat3d_scalar_prepare:
        # Scalar elements continue through k = n-2.
        movq    %rsi, %r11
        decq    %r11                    # n-1
        cmpq    %r11, %r10
        jge     .Lheat3d_row_done

        .p2align 4
.Lheat3d_scalar_loop:
        vmovsd  (%rax,%r10,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%rbp,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%rbx,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2

        vmovsd  (%r13,%r10,8), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%r12,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        vmovsd  8(%rax,%r10,8), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vmovsd  -8(%rax,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2

        vmovsd  %xmm2, (%r14,%r10,8)

        incq    %r10
        cmpq    %r11, %r10
        jl      .Lheat3d_scalar_loop

.Lheat3d_row_done:
        incq    %r9
        cmpq    %r11, %r9
        jl      .Lheat3d_j_loop

        incq    %r8
        cmpq    %r11, %r8
        jl      .Lheat3d_i_loop

        # Exchange source and destination for the next half-step.
        xchgq   %rdx, %rcx
        decq    %rdi
        jne     .Lheat3d_half_step

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        vzeroupper
        ret

        .size heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
