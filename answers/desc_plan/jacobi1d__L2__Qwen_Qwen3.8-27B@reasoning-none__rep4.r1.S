    .globl jacobi1d
    .type jacobi1d, @function
    .section .rodata
    .align 8
.Lconst_1_3:
    .quad 0x3FE5555555555555

    .text
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V x86-64):
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # Save tsteps in rbx (callee-saved)
    movq    %rdi, %rbx

    # Save base pointers
    movq    %rdx, %r12      # r12 = A base
    movq    %rcx, %r13      # r13 = B base

    # m = n - 2 (number of interior elements)
    leaq    -2(%rsi), %r15  # r15 = m = n - 2

    # k = m / 4 (number of full vector iterations)
    movq    %r15, %r14
    sarq    $2, %r14        # r14 = k

    # rem = m % 4
    movq    %r15, %r11
    andq    $3, %r11        # r11 = rem (using r11 as scratch, not callee-saved)

    # Check if tsteps == 0
    cmpq    $0, %rbx
    je      .Ldone

    # Load 1/3.0 constant into ymm4
    movsd   .Lconst_1_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm4

    # Also keep 1/3.0 in xmm0 for scalar operations
    movsd   .Lconst_1_3(%rip), %xmm4

.Louter:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    # Vector part: k iterations
    movq    %r12, %rax      # rax = A base (source)
    leaq    8(%r13), %rcx   # rcx = B + 8 (destination, starting at B[1])
    movq    %r14, %rdi      # rdi = k (loop counter)

.Lvec_p1:
    testq   %rdi, %rdi
    je      .Lscalar_p1
    vmovup  0(%rax), %ymm0      # A[i-1..i+2]
    vmovup  8(%rax), %ymm1      # A[i..i+3]
    vmovup  16(%rax), %ymm2     # A[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovup  %ymm0, 0(%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdi
    jmp     .Lvec_p1

.Lscalar_p1:
    # Scalar tail for Phase 1: process rem elements
    movq    %r11, %rdi      # rdi = rem
    testq   %rdi, %rdi
    je      .Lphase2

.Lscalar_p1_loop:
    vmovsd  0(%rax), %ymm0
    vmovsd  8(%rax), %ymm1
    vmovsd  16(%rax), %ymm2
    vaddsd  %ymm1, %ymm0, %ymm3
    vaddsd  %ymm2, %ymm3, %ymm0
    vmulsd  %xmm4, %ymm0, %ymm0
    vmovsd  %ymm0, 0(%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lscalar_p1_loop

.Lphase2:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    # Vector part: k iterations
    movq    %r13, %rax      # rax = B base (source)
    leaq    8(%r12), %rcx   # rcx = A + 8 (destination, starting at A[1])
    movq    %r14, %rdi      # rdi = k

.Lvec_p2:
    testq   %rdi, %rdi
    je      .Lscalar_p2
    vmovup  0(%rax), %ymm0
    vmovup  8(%rax), %ymm1
    vmovup  16(%rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovup  %ymm0, 0(%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdi
    jmp     .Lvec_p2

.Lscalar_p2:
    # Scalar tail for Phase 2: process rem elements
    movq    %r11, %rdi      # rdi = rem
    testq   %rdi, %rdi
    je      .Louter_end

.Lscalar_p2_loop:
    vmovsd  0(%rax), %ymm0
    vmovsd  8(%rax), %ymm1
    vmovsd  16(%rax), %ymm2
    vaddsd  %ymm1, %ymm0, %ymm3
    vaddsd  %ymm2, %ymm3, %ymm0
    vmulsd  %xmm4, %ymm0, %ymm0
    vmovsd  %ymm0, 0(%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lscalar_p2_loop

.Louter_end:
    decq    %rbx
    jnz     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
