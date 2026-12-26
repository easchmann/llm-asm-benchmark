.section .rodata
.p2align 3
.LC_0_125:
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

    # rdi = number of A->B / B->A half-steps.
    addq    %rdi, %rdi

    # r15 = 8*n*n, the byte distance between adjacent i-planes.
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15

    # Vector loop bound: 1 + ((n-2) & -4).
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11

    vbroadcastsd .LC_0_125(%rip), %ymm15

.Lhalfstep_test:
    testq   %rdi, %rdi
    je      .Lreturn

    movq    $1, %r8                  # i = 1

.Li_loop:
    # Continue while i < n-1, equivalently i+1 < n.
    leaq    1(%r8), %rax
    cmpq    %rsi, %rax
    jge     .Lhalfstep_done

    movq    $1, %r9                  # j = 1

.Lj_loop:
    # Continue while j < n-1.
    leaq    1(%r9), %rax
    cmpq    %rsi, %rax
    jge     .Lnext_i

    # Form source and destination pointers to element (i,j,0).
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax                # i*n + j
    imulq   %rsi, %rax               # (i*n + j)*n
    leaq    (%rcx,%rax,8), %r14      # destination line
    leaq    (%rdx,%rax,8), %rax      # source line

    movq    %rax, %rbx
    subq    %r15, %rbx               # line (i-1,j)
    movq    %rax, %rbp
    addq    %r15, %rbp               # line (i+1,j)

    leaq    (,%rsi,8), %r10          # 8*n
    movq    %rax, %r12
    subq    %r10, %r12               # line (i,j-1)
    movq    %rax, %r13
    addq    %r10, %r13               # line (i,j+1)

    movq    $1, %r10                 # k = 1

.Lvector_test:
    cmpq    %r11, %r10
    jge     .Lscalar_prepare

    # ymm0 = centre, ymm1 = 2*centre.
    vmovupd (%rax,%r10,8), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1

    # ymm2 = 0.125 * (A(i+1,j,k) - 2*c + A(i-1,j,k)).
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rbx,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2

    # ymm3 = the analogous j-direction term.
    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r12,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3

    vaddpd  %ymm3, %ymm2, %ymm2

    # ymm4 = the analogous k-direction term.
    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vmovupd -8(%rax,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4

    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2      # add the centre last
    vmovupd %ymm2, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lvector_test

.Lscalar_prepare:
    # For the scalar loop keep r10 = k+1.  Then the loop condition
    # k < n-1 is simply r10 < n, and centre k is at displacement -8.
    incq    %r10

.Lscalar_loop:
    cmpq    %rsi, %r10
    jge     .Lline_done

    vmovsd  -8(%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    # i-direction term.
    vmovsd  -8(%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  -8(%rbx,%r10,8), %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2

    # j-direction term.
    vmovsd  -8(%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vmovsd  -8(%r12,%r10,8), %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3

    vaddsd  %xmm3, %xmm2, %xmm2

    # k-direction term: k+1 is at displacement 0, k-1 at -16.
    vmovsd  (%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vmovsd  -16(%rax,%r10,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4

    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, -8(%r14,%r10,8)

    incq    %r10
    jmp     .Lscalar_loop

.Lline_done:
    incq    %r9
    jmp     .Lj_loop

.Lnext_i:
    incq    %r8
    jmp     .Li_loop

.Lhalfstep_done:
    xchgq   %rdx, %rcx               # swap source and destination
    decq    %rdi
    jmp     .Lhalfstep_test

.Lreturn:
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
