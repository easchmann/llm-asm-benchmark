    .section .rodata
    .p2align 3
.LC_0125:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Two half-steps per full step: A -> B, then B -> A.
    leaq    (%rdi,%rdi), %rdi

    # r15 = 8*n*n, the byte distance between adjacent i-planes.
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    vbroadcastsd .LC_0125(%rip), %ymm15

.Lhalf_step:
    movl    $1, %r8d                  # i = 1

.Li_loop:
    movl    $1, %r9d                  # j = 1

.Lj_loop:
    # Byte offset of element (i,j,0): 8*((i*n+j)*n).
    movq    %r8, %r14
    imulq   %rsi, %r14
    addq    %r9, %r14
    imulq   %rsi, %r14
    shlq    $3, %r14

    # rax = source line, r14 = corresponding destination line.
    movq    %rdx, %rax
    addq    %r14, %rax
    addq    %rcx, %r14

    # The five neighboring lines used by the stencil.
    movq    %rax, %rbx
    subq    %r15, %rbx                # line (i-1,j)
    leaq    (%rax,%r15), %rbp         # line (i+1,j)
    imulq   $-8, %rsi, %r12
    addq    %rax, %r12                # line (i,j-1)
    leaq    (%rax,%rsi,8), %r13       # line (i,j+1)

    # Vector endpoint: 1 + ((n-2) & -4).
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11

    movl    $1, %r10d                 # k = 1
    cmpq    %r11, %r10
    jge     .Lscalar_prep

.Lvector_loop:
    # ymm0 = centre, ymm1 = centre + centre.
    vmovupd (%rax,%r10,8), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1

    # D_i = A(i+1) - 2*centre + A(i-1).
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2

    # D_j = A(j+1) - 2*centre + A(j-1).
    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3

    # D_k = A(k+1) - 2*centre + A(k-1).
    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4

    # centre + 0.125 * ((D_i + D_j) + D_k).
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lvector_loop

.Lscalar_prep:
    # The remaining k values satisfy k < n-1.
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
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)

    incq    %r10
    cmpq    %r11, %r10
    jl      .Lscalar_loop

.Lrow_done:
    # r11 is n-1, so interior loops continue while index < n-1.
    incq    %r9
    cmpq    %r11, %r9
    jl      .Lj_loop

    incq    %r8
    cmpq    %r11, %r8
    jl      .Li_loop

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
    .section .note.GNU-stack,"",@progbits
