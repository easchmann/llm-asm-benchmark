    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    movq    %rsp, %rbp

    movq    %rdi, %r15    # tsteps
    movq    %rsi, %r14    # n
    movq    %rdx, %r12    # A
    movq    %rcx, %r13    # B

    movq    %r14, %rbx
    imulq   $8, %rbx      # rbx = n*8

    movq    $1, %r11      # r11 = 1 (initial i/j)
    # n-1 for boundary checks
    leaq    -1(%r14), %r10  # r10 = n-1

    movq    %r15, %rax
    testq   %rax, %rax
    jle     .Lret

.Ltsteps:
    decq    %rax

    # Phase 1: A -> B
    movq    $1, %rcx      # i = 1
.Lp1_row:
    cmpq    %r10, %rcx    # i < n-1 (i.e., i <= n-2)
    jge     .Lphase2
    movq    $1, %rdx      # j = 1
.Lp1_col:
    cmpq    %r10, %rdx    # j < n-1
    jge     .Lp1_next_row
    # Compute and store
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax), %r8
    movq    %rcx, %rax
    leaq    -1(%rax), %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax), %r9
    movq    %rcx, %rax
    leaq    1(%rax), %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax), %r10

    movq    %rdx, %rax
    imulq   $8, %rax
    vmovsd  (%r9, %rax), %xmm1
    vmovsd  (%r8, %rax), %xmm2
    vmovsd  (%r10, %rax), %xmm3
    movq    %rdx, %r11
    leaq    -1(%r11), %r11
    imulq   $8, %r11
    vmovsd  (%r8, %r11), %xmm4
    movq    %rdx, %r11
    leaq    1(%r11), %r11
    imulq   $8, %r11
    vmovsd  (%r8, %r11), %xmm5

    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  .LC0(%rip), %xmm1, %xmm1

    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax), %rax
    movq    %rdx, %r11
    imulq   $8, %r11
    vmovsd  %xmm1, (%rax, %r11)

    addq    $1, %rdx
    jmp     .Lp1_col
.Lp1_next_row:
    addq    $1, %rcx
    jmp     .Lp1_row

.Lphase2:
    movq    $1, %rcx
.Lp2_row:
    cmpq    %r10, %rcx
    jge     .Lcheck
    movq    $1, %rdx
.Lp2_col:
    cmpq    %r10, %rdx
    jge     .Lp2_next_row
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax), %r8
    movq    %rcx, %rax
    leaq    -1(%rax), %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax), %r9
    movq    %rcx, %rax
    leaq    1(%rax), %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax), %r10

    movq    %rdx, %rax
    imulq   $8, %rax
    vmovsd  (%r9, %rax), %xmm1
    vmovsd  (%r8, %rax), %xmm2
    vmovsd  (%r10, %rax), %xmm3
    movq    %rdx, %r11
    leaq    -1(%r11), %r11
    imulq   $8, %r11
    vmovsd  (%r8, %r11), %xmm4
    movq    %rdx, %r11
    leaq    1(%r11), %r11
    imulq   $8, %r11
    vmovsd  (%r8, %r11), %xmm5

    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  .LC0(%rip), %xmm1, %xmm1

    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax), %rax
    movq    %rdx, %r11
    imulq   $8, %r11
    vmovsd  %xmm1, (%rax, %r11)

    addq    $1, %rdx
    jmp     .Lp2_col
.Lp2_next_row:
    addq    $1, %rcx
    jmp     .Lp2_row

.Lcheck:
    testq   %rax, %rax
    jg      .Ltsteps

.Lret:
    vzeroupper
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad 0x3FC999999999999A
    .size jacobi2d, .-jacobi2d
