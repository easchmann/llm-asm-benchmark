    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
.LC_0125:
    .quad 0x3FC0000000000000   # 0.125
    .quad 0x3FC0000000000000
    .quad 0x3FC0000000000000
    .quad 0x3FC0000000000000

    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # rbp = 8*n (bytes per j-row)
    movq    %rsi, %rbp
    shlq    $3, %rbp

    # r12 = n-1
    movq    %rsi, %r12
    decq    %r12

    # r14 = 2*tsteps (half-steps)
    movq    %rdi, %r14
    shlq    $1, %r14

.Lhalfstep:
    testq   %r14, %r14
    jz      .Ldone

    # rdx = source, rcx = destination
    movq    $1, %r8              # i = 1
.Li_loop:
    cmpq    %r12, %r8
    jge     .Lnext_half

    movq    $1, %r9              # j = 1
.Lj_loop:
    cmpq    %r12, %r9
    jge     .Lnext_i

    # Compute byte offset: (i*n + j)*n * 8
    movq    %r8, %rax
    imulq   %r15, %rax           # rax = i * 8*n*n
    movq    %r9, %rbx
    imulq   %rbp, %rbx           # rbx = j * 8*n
    addq    %rbx, %rax           # rax = total byte offset

    # Source center line base
    leaq    (%rdx, %rax), %r13   # r13 = src + (i*n+j)*n*8
    # Destination center line base
    leaq    (%rcx, %rax), %r14   # r14 = dst + (i*n+j)*n*8

    # k loop: scalar for each k from 1 to n-2
    movq    $1, %r10
.Lk_loop:
    cmpq    %r12, %r10
    jge     .Lk_done

    # Compute 8*k
    movq    %r10, %rax
    shlq    $3, %rax             # rax = 8*k

    # Center pointer: r13 + rax
    leaq    (%r13, %rax), %r11   # r11 = &center

    # Load center
    vmovsd  (%r11), %xmm0        # xmm0 = A[i][j][k]

    # i-1: (r13 - r15) + 8*k
    leaq    (%r13, %rax), %r11
    subq    %r15, %r11
    vmovsd  (%r11), %xmm1        # xmm1 = A[i-1][j][k]

    # i+1: (r13 + r15) + 8*k
    leaq    (%r13, %rax), %r11
    addq    %r15, %r11
    vmovsd  (%r11), %xmm2        # xmm2 = A[i+1][j][k]

    # j-1: (r13 - rbp) + 8*k
    leaq    (%r13, %rax), %r11
    subq    %rbp, %r11
    vmovsd  (%r11), %xmm3        # xmm3 = A[i][j-1][k]

    # j+1: (r13 + rbp) + 8*k
    leaq    (%r13, %rax), %r11
    addq    %rbp, %r11
    vmovsd  (%r11), %xmm4        # xmm4 = A[i][j+1][k]

    # k-1: r13 + 8*k - 8
    leaq    (%r13, %rax), %r11
    subq    $8, %r11
    vmovsd  (%r11), %xmm5        # xmm5 = A[i][j][k-1]

    # k+1: r13 + 8*k + 8
    leaq    (%r13, %rax), %r11
    addq    $8, %r11
    vmovsd  (%r11), %xmm6        # xmm6 = A[i][j][k+1]

    # Sum of 6 neighbors
    vaddsd  %xmm1, %xmm2, %xmm1  # (i-1) + (i+1)
    vaddsd  %xmm3, %xmm4, %xmm3  # (j-1) + (j+1)
    vaddsd  %xmm5, %xmm6, %xmm5  # (k-1) + (k+1)
    vaddsd  %xmm3, %xmm1, %xmm1  # (i terms) + (j terms)
    vaddsd  %xmm5, %xmm1, %xmm1  # + (k terms) => sum of 6 neighbors

    # 0.125 * sum
    vmulsd  .LC_0125(%rip), %xmm1, %xmm1

    # 0.25 * center = 2 * 0.125 * center
    vmulsd  .LC_0125(%rip), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm2, %xmm2  # 0.25 * center

    # result = 0.125*sum + 0.25*center
    vaddsd  %xmm2, %xmm1, %xmm1

    # Store to destination
    leaq    (%r14, %rax), %r11
    vmovsd  %xmm1, (%r11)

    incq    %r10
    jmp     .Lk_loop

.Lk_done:
    incq    %r9
    jmp     .Lj_loop

.Lnext_i:
    incq    %r8
    jmp     .Li_loop

.Lnext_half:
    xchgq   %rdx, %rcx
    decq    %r14
    jmp     .Lhalfstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size heat3d, .-heat3d
