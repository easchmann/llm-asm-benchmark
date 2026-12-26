    .text
    .globl jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    movq    %rdi, %r14         # tsteps
    movq    %rsi, %r15         # n
    movq    %rdx, %r12         # A
    movq    %rcx, %r13         # B

    # Load 0.2 into xmm6
    movsd   .LC0(%rip), %xmm6

    # r8 = n * 8 (stride for one row in bytes)
    movq    %r15, %r8
    shlq    $3, %r8

    movq    %r14, %r11         # time step counter

.Ltime:
    # r10 = n - 1 (loop bound for i and j)
    leaq    -1(%r15), %r10

    # Phase 1: B = 0.2 * stencil(A)
    movq    $1, %rbx           # i = 1

.Lout1:
    # rdx = i * n
    imulq   %r15, %rbx, %rdx

    movq    $1, %rax           # j = 1

.Lin1:
    # offset = (i*n + j) * 8
    leaq    (%rdx, %rax), %rcx
    shlq    $3, %rcx

    # Load 5 values from A
    movsd   0(%r12, %rcx), %xmm0    # center
    movsd   -8(%r12, %rcx), %xmm1   # left
    movsd   8(%r12, %rcx), %xmm2    # right

    # above = A + rcx - n*8
    leaq    -8(%r12, %rcx, 1), %r9  # This is wrong, let me recalculate
    # Actually: above address = A + (i*n+j)*8 - n*8 = A + rcx - r8
    # below address = A + rcx + r8
    leaq    (%r12, %rcx), %r9
    subq    %r8, %r9
    movsd   0(%r9), %xmm3           # above

    leaq    (%r12, %rcx), %r9
    addq    %r8, %r9
    movsd   0(%r9), %xmm4           # below

    # Sum and scale
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm6, %xmm0

    movsd   %xmm0, 0(%r13, %rcx)

    incq    %rax
    cmpq    %r10, %rax
    jle     .Lin1

    incq    %rbx
    cmpq    %r10, %rbx
    jle     .Lout1

    # Phase 2: A = 0.2 * stencil(B)
    movq    $1, %rbx

.Lout2:
    imulq   %r15, %rbx, %rdx

    movq    $1, %rax

.Lin2:
    leaq    (%rdx, %rax), %rcx
    shlq    $3, %rcx

    movsd   0(%r13, %rcx), %xmm0
    movsd   -8(%r13, %rcx), %xmm1
    movsd   8(%r13, %rcx), %xmm2

    leaq    (%r13, %rcx), %r9
    subq    %r8, %r9
    movsd   0(%r9), %xmm3

    leaq    (%r13, %rcx), %r9
    addq    %r8, %r9
    movsd   0(%r9), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm6, %xmm0

    movsd   %xmm0, 0(%r12, %rcx)

    incq    %rax
    cmpq    %r10, %rax
    jle     .Lin2

    incq    %rbx
    cmpq    %r10, %rbx
    jle     .Lout2

    decq    %r11
    jnz     .Ltime

    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .data
    .align 8
.LC0:
    .value  0x3FC999999999999A
    .size   .LC0, 8

    .section .note.GNU-stack,"",@progbits
