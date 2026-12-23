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
    jg      .Lp1done

    movq    $1, %rbx
.Lj1:
    cmpq    %r8, %rbx
    jg      .Lnxti1

.Lc1:
    # Calculate linear byte offset: (i * n + j) * 8
    movq    %r13, %r11
    imulq   %rax, %r11
    addq    %rbx, %r11
    salq    $3, %r11        # r11 = byte offset

    # Load center and neighbors from A
    leaq    (%r14, %r11), %r11 # r11 = ptr to A[i][j]
    movsd   (%r11), %xmm1        # center
    movsd   -8(%r11), %xmm2      # left
    movsd   8(%r11), %xmm3       # right

    # Up
    movq    %r11, %r10
    subq    %r9, %r10            # r10 = ptr to A[i-1][j]
    movsd   (%r10), %xmm4

    # Down
    movq    %r11, %r10
    addq    %r9, %r10            # r10 = ptr to A[i+1][j]
    movsd   (%r10), %xmm5

    # Compute 0.2 * (sum)
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Write to B
    # Recalculate offset for B
    movq    %r13, %r10
    imulq   %rax, %r10
    addq    %rbx, %r10
    salq    $3, %r10
    leaq    (%r15, %r10), %r10   # r10 = ptr to B[i][j]
    movsd   %xmm1, (%r10)

    jmp     .Lnxtj1

.Lnxtj1:
    addq    $1, %rbx
    jmp     .Lj1

.Lnxti1:
    addq    $1, %rax
    jmp     .Li1

.Lp1done:
    # Pass 2: B -> A
    movq    $1, %rax
.Li2:
    cmpq    %r8, %rax
    jg      .Lp2done

    movq    $1, %rbx
.Lj2:
    cmpq    %r8, %rbx
    jg      .Lnxti2

.Lc2:
    # Calculate linear byte offset: (i * n + j) * 8
    movq    %r13, %r11
    imulq   %rax, %r11
    addq    %rbx, %r11
    salq    $3, %r11        # r11 = byte offset

    # Load center and neighbors from B
    leaq    (%r15, %r11), %r11 # r11 = ptr to B[i][j]
    movsd   (%r11), %xmm1        # center
    movsd   -8(%r11), %xmm2      # left
    movsd   8(%r11), %xmm3       # right

    # Up
    movq    %r11, %r10
    subq    %r9, %r10            # r10 = ptr to B[i-1][j]
    movsd   (%r10), %xmm4

    # Down
    movq    %r11, %r10
    addq    %r9, %r10            # r10 = ptr to B[i+1][j]
    movsd   (%r10), %xmm5

    # Compute 0.2 * (sum)
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Write to A
    # Recalculate offset for A
    movq    %r13, %r10
    imulq   %rax, %r10
    addq    %rbx, %r10
    salq    $3, %r10
    leaq    (%r14, %r10), %r10   # r10 = ptr to A[i][j]
    movsd   %xmm1, (%r10)

    jmp     .Lnxtj2

.Lnxtj2:
    addq    $1, %rbx
    jmp     .Lj2

.Lnxti2:
    addq    $1, %rax
    jmp     .Li2

.Lp2done:
    addq    $1, %r10
    jmp     .Lstep_loop

.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0:
    .double 0.2
    .text

    .size jacobi2d, .-jacobi2d
