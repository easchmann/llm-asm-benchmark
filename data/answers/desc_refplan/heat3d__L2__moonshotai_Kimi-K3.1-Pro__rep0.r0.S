        .section .rodata
        .p2align 3
.LC_0_125:
        .double 0.125

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Each time step consists of an A->B and a B->A half-step.
        addq    %rdi, %rdi

        # Bytes per i-plane.
        movq    %rsi, %r15
        imulq   %rsi, %r15
        salq    $3, %r15

        # Vector loop starts at k=1 and stops at this end value.
        movq    %rsi, %r11
        subq    $2, %r11
        andq    $-4, %r11
        incq    %r11

        vbroadcastsd .LC_0_125(%rip), %ymm15

.Lhalf_step:
        movq    $1, %r8                  # i = 1

.Li_loop:
        movq    $1, %r9                  # j = 1

.Lj_loop:
        # Form source and destination pointers for line (i,j,0).
        movq    %r8, %r10
        imulq   %rsi, %r10
        addq    %r9, %r10
        imulq   %rsi, %r10               # (i*n + j)*n
        leaq    (%rdx,%r10,8), %rax
        leaq    (%rcx,%r10,8), %r14

        # The four neighboring lines in the i and j directions.
        movq    %rsi, %r10
        salq    $3, %r10                 # 8*n
        movq    %rax, %rbx
        subq    %r15, %rbx               # line (i-1,j,0)
        leaq    (%rax,%r15), %rbp        # line (i+1,j,0)
        movq    %rax, %r12
        subq    %r10, %r12               # line (i,j-1,0)
        leaq    (%rax,%r10), %r13        # line (i,j+1,0)

        movq    $1, %r10                 # k = 1

.Lvector_test:
        cmpq    %r11, %r10
        jge     .Lscalar_test

        # ymm0 = centre, ymm1 = centre + centre.
        vmovupd (%rax,%r10,8), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1

        # D_i, with the specified subtraction/addition order.
        vmovupd (%rbp,%r10,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd (%rbx,%r10,8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2

        # D_j.
        vmovupd (%r13,%r10,8), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r12,%r10,8), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        # D_k.
        vmovupd 8(%rax,%r10,8), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vmovupd -8(%rax,%r10,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4

        # centre + 0.125 * ((D_i + D_j) + D_k).
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r14,%r10,8)

        addq    $4, %r10
        jmp     .Lvector_test

        # On entry to each test, r10 is the next candidate k.  Incrementing
        # it before the test permits a direct comparison against n.  Thus,
        # inside the scalar body r10 = k+1, and all addresses use that fact.
.Lscalar_test:
        incq    %r10
        cmpq    %rsi, %r10
        jge     .Lrow_done

        vmovsd  -8(%rax,%r10,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  -8(%rbp,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  -8(%rbx,%r10,8), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        vmovsd  -8(%r13,%r10,8), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vmovsd  -8(%r12,%r10,8), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        vmovsd  (%rax,%r10,8), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vmovsd  -16(%rax,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, -8(%r14,%r10,8)

        jmp     .Lscalar_test

.Lrow_done:
        # Continue while the incremented j satisfies j < n-1.
        incq    %r9
        leaq    1(%r9), %r10
        cmpq    %rsi, %r10
        jl      .Lj_loop

        # Continue while the incremented i satisfies i < n-1.
        incq    %r8
        leaq    1(%r8), %r9
        cmpq    %rsi, %r9
        jl      .Li_loop

        xchgq   %rdx, %rcx
        decq    %rdi
        jnz     .Lhalf_step

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
