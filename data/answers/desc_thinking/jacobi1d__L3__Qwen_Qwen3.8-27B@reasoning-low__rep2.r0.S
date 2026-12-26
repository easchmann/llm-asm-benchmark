    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.LC_one_third:
        .quad   0x3FD5555555555555
        .quad   0x3FD5555555555555
        .quad   0x3FD5555555555555
        .quad   0x3FD5555555555555

    .text
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    movq    %rdi, %rbx          # rbx = tsteps
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r14          # r14 = B

    # Precompute loop parameters
    # num_vec = (n-2) / 4  (full AVX2 groups of 4)
    movq    %r12, %r15
    subq    $2, %r15
    shrq    $2, %r15

    # tail = (n-2) % 4  (remaining scalar elements)
    movq    %r12, %r11
    subq    $2, %r11
    andq    $3, %r11

    # Load broadcast 1/3 into ymm3
    vmovups .LC_one_third(%rip), %ymm3

.Louter:
    testq   %rbx, %rbx
    jle     .Ldone

    # ==== Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2 ====
    movq    %r13, %rax          # rax = &A[0]
    leaq    8(%r14), %rcx       # rcx = &B[1]
    movq    %r15, %r10          # r10 = num_vec

.Lvec_b:
    testq   %r10, %r10
    je      .Ltail_b

    # Load three overlapping 4-element windows
    vmovups (%rax), %ymm0       # A[k*4 .. k*4+3]
    vmovups 8(%rax), %ymm1      # A[k*4+1 .. k*4+4]
    vmovups 16(%rax), %ymm2     # A[k*4+2 .. k*4+5]

    # Sum and scale
    vaddps  %ymm1, %ymm0, %ymm0
    vaddps  %ymm2, %ymm0, %ymm0
    vmulps  %ymm3, %ymm0, %ymm0

    vmovups %ymm0, (%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %r10
    jmp     .Lvec_b

.Ltail_b:
    movq    %r11, %r10
.Ltail_b_loop:
    testq   %r10, %r10
    je      .Lb_done
    movsd   (%rax), %xmm0       # A[i-1]
    movsd   8(%rax), %xmm1      # A[i]
    addsd   %xmm0, %xmm1
    movsd   16(%rax), %xmm0     # A[i+1]
    addsd   %xmm0, %xmm1
    mulsd   %xmm3, %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jmp     .Ltail_b_loop

.Lb_done:
    # ==== Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2 ====
    movq    %r14, %rax          # rax = &B[0]
    leaq    8(%r13), %rcx       # rcx = &A[1]
    movq    %r15, %r10

.Lvec_a:
    testq   %r10, %r10
    je      .Ltail_a

    vmovups (%rax), %ymm0
    vmovups 8(%rax), %ymm1
    vmovups 16(%rax), %ymm2
    vaddps  %ymm1, %ymm0, %ymm0
    vaddps  %ymm2, %ymm0, %ymm0
    vmulps  %ymm3, %ymm0, %ymm0
    vmovups %ymm0, (%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %r10
    jmp     .Lvec_a

.Ltail_a:
    movq    %r11, %r10
.Ltail_a_loop:
    testq   %r10, %r10
    je      .La_done
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   16(%rax), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm3, %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jmp     .Ltail_a_loop

.La_done:
    decq    %rbx
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
