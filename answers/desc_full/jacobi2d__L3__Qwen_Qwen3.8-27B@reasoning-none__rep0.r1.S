    .text
    .globl jacobi2d
    .type  jacobi2d, @function

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    cmpq    $3, %r13
    jle     .Lret

    movq    %r13, %r8
    subq    $2, %r8         # r8 = n-2 (last interior index)

    movq    %r13, %r9
    salq    $3, %r9         # r9 = n*8 (bytes per row)

    movsd   .LC0, %xmm0     # xmm0 = 0.2

    movq    $0, %r10
.Lstep_loop:
    cmpq    %r12, %r10
    jge     .Lret

    # Pass 1: A -> B
    movq    $1, %rax
.Li1:
    cmpq    %r8, %rax
    jle     .Lj1
    jmp     .Lp1done

.Lj1:
    movq    $1, %rbx
.Lji1:
    cmpq    %r8, %rbx
    jle     .Lc1
    jmp     .Lnxti1

.Lc1:
    # Compute linear index for A: rax * n + rbx, then multiply by 8
    movq    %r13, %r11
    imulq   %rax, %r11
    addq    %rbx, %r11
    salq    $3, %r11
    leaq    (%r14, %r11), %r11

    # Load center and four neighbors from A
    movsd   (%r11), %xmm1        # center
    movsd   -8(%r11), %xmm2      # left
    movsd   8(%r11), %xmm3       # right
    movsd   -%r9(%r11), %xmm4    # up
    movsd   %r9(%r11), %xmm5     # down

    # Sum and scale
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Write to B at same linear index
    movq    %r13, %r11
    imulq   %rax, %r11
    addq    %rbx, %r11
    salq    $3, %r11
    leaq    (%r15, %r11), %r11
    movsd   %xmm1, (%r11)

    jmp     .Lnxtj1

.Lnxtj1:
    addq    $1, %rbx
    jmp     .Lji1

.Lnxti1:
    addq    $1, %rax
    jmp     .Li1

.Lp1done:
    # Pass 2: B -> A
    movq    $1, %rax
.Li2:
    cmpq    %r8, %rax
    jle     .Lj2
    jmp     .Lp2done

.Lj2:
    movq    $1, %rbx
.Lji2:
    cmpq    %r8, %rbx
    jle     .Lc2
    jmp     .Lnxti2

.Lc2:
    # Compute linear index for B: rax * n + rbx, then multiply by 8
    movq    %r13, %r11
    imulq   %rax, %r11
    addq    %rbx, %r11
    salq    $3, %r11
    leaq    (%r15, %r11), %r11

    # Load center and four neighbors from B
    movsd   (%r11), %xmm1        # center
    movsd   -8(%r11), %xmm2      # left
    movsd   8(%r11), %xmm3       # right
    movsd   -%r9(%r11), %xmm4    # up
    movsd   %r9(%r11), %xmm5     # down

    # Sum and scale
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Write to A at same linear index
    movq    %r13, %r11
    imulq   %rax, %r11
    addq    %rbx, %r11
    salq    $3, %r11
    leaq    (%r14, %r11), %r11
    movsd   %xmm1, (%r11)

    jmp     .Lnxtj2

.Lnxtj2:
    addq    $1, %rbx
    jmp     .Lji2

.Lnxti2:
    addq    $1, %rax
    jmp     .Li2

.Lp2done:
    addq    $1, %r10
    jmp     .Lstep_loop

.Lret:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.LC0:
    .double 0.2

    .size jacobi2d, .-jacobi2d
