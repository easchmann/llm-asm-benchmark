        .section .rodata
        .align 8
.LC_0_125:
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

        # rdi = number of half-steps, r15 = bytes per i-plane.
        addq    %rdi, %rdi
        movq    %rsi, %r15
        imulq   %rsi, %r15
        salq    $3, %r15

        vbroadcastsd .LC_0_125(%rip), %ymm15

.Lhalf_step:
        movq    $1, %r8                  # i = 1

.Li_loop:
        leaq    -1(%rsi), %rax
        cmpq    %rax, %r8
        jge     .Lend_half_step           # i >= n-1

        movq    $1, %r9                  # j = 1

.Lj_loop:
        leaq    -1(%rsi), %rax
        cmpq    %rax, %r9
        jge     .Lnext_i                  # j >= n-1

        # Form the element offset ((i*n + j)*n), then the source and
        # destination pointers to element (i,j,0).
        movq    %r8, %rax
        imulq   %rsi, %rax
        addq    %r9, %rax
        imulq   %rsi, %rax
        movq    %rax, %r14
        leaq    (%rdx,%rax,8), %rax
        leaq    (%rcx,%r14,8), %r14

        # Neighbouring i and j lines.
        movq    %rax, %rbx
        subq    %r15, %rbx                # line (i-1,j)
        movq    %rax, %rbp
        addq    %r15, %rbp                # line (i+1,j)

        movq    %rsi, %r10
        salq    $3, %r10                  # bytes per j-line
        movq    %rax, %r12
        subq    %r10, %r12                # line (i,j-1)
        movq    %rax, %r13
        addq    %r10, %r13                # line (i,j+1)

        # Vector loop covers groups of four interior k values.
        # r11 = 1 + ((n-2) & -4).
        movq    %rsi, %r11
        subq    $2, %r11
        andq    $-4, %r11
        addq    $1, %r11
        movq    $1, %r10                  # k = 1

.Lvector_test:
        cmpq    %r11, %r10
        jge     .Lscalar_setup

        # ymm0 = centre, ymm1 = 2*centre.
        vmovupd (%rax,%r10,8), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1

        # d_i
        vmovupd (%rbp,%r10,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rbx,%r10,8), %ymm2, %ymm2

        # d_j
        vmovupd (%r13,%r10,8), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r12,%r10,8), %ymm3, %ymm3

        # d_k
        vmovupd 8(%rax,%r10,8), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4

        # centre + 0.125 * ((d_i + d_j) + d_k)
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm0
        vmovupd %ymm0, (%r14,%r10,8)

        addq    $4, %r10
        jmp     .Lvector_test

.Lscalar_setup:
        # The vector bound is no longer needed; reuse r11 for n-1.
        leaq    -1(%rsi), %r11
        cmpq    %r11, %r10
        jge     .Lrow_done

.Lscalar_loop:
        vmovsd  (%rax,%r10,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%rbp,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rbx,%r10,8), %xmm2, %xmm2

        vmovsd  (%r13,%r10,8), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r12,%r10,8), %xmm3, %xmm3

        vmovsd  8(%rax,%r10,8), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm0
        vmovsd  %xmm0, (%r14,%r10,8)

        incq    %r10
        cmpq    %r11, %r10
        jl      .Lscalar_loop

.Lrow_done:
        incq    %r9
        jmp     .Lj_loop

.Lnext_i:
        incq    %r8
        jmp     .Li_loop

.Lend_half_step:
        xchgq   %rdx, %rcx                # swap source and destination
        decq    %rdi
        jnz     .Lhalf_step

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
