    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Defensive entry guards.
    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %rbx              # remaining time steps
    leaq    -2(%rsi), %r12          # m = n - 2
    leaq    (,%rsi,8), %r13         # row stride = 8*n
    movq    %rdx, %r14              # source = A
    movq    %rcx, %r15              # destination = B

    leaq    (,%r12,8), %rdx         # L = 8*m
    movq    %r12, %rdi
    andq    $-4, %rdi               # m rounded down to a multiple of 4
    shlq    $3, %rdi                # V = vectorized interior bytes per row

    vbroadcastsd .LC0(%rip), %ymm15 # four copies of 0.2

.Ltime_loop:
    movq    $2, %rbp                # two half-steps per time step

.Lhalf_step:
    movq    %r12, %rsi              # interior rows remaining

    # Pointers initially address column 1 of rows 1, 0, and 2.
    leaq    8(%r14,%r13), %r8       # source[i,1]
    leaq    8(%r15,%r13), %r9       # destination[i,1]
    movq    %r8, %r10
    subq    %r13, %r10              # source[i-1,1]
    leaq    (%r8,%r13), %r11        # source[i+1,1]

.Lrow_loop:
    xorl    %ecx, %ecx              # k = 0

.Lvector_test:
    cmpq    %rdi, %rcx
    jge     .Lscalar_test

    vmovupd (%r8,%rcx), %ymm0       # centre
    vmovupd -8(%r8,%rcx), %ymm1     # left
    vmovupd 8(%r8,%rcx), %ymm2      # right
    vmovupd (%r10,%rcx), %ymm3      # up
    vmovupd (%r11,%rcx), %ymm4      # down

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx)

    addq    $32, %rcx
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %rdx, %rcx
    jge     .Lrow_done

    vmovsd  (%r8,%rcx), %xmm0       # centre
    vmovsd  -8(%r8,%rcx), %xmm1     # left
    vmovsd  8(%r8,%rcx), %xmm2      # right
    vmovsd  (%r10,%rcx), %xmm3      # up
    vmovsd  (%r11,%rcx), %xmm4      # down

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rcx)

    addq    $8, %rcx
    jmp     .Lscalar_test

.Lrow_done:
    addq    %r13, %r8
    addq    %r13, %r9
    addq    %r13, %r10
    addq    %r13, %r11
    decq    %rsi
    jnz     .Lrow_loop

    # Exchange source and destination for the next half-step.
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    decq    %rbp
    jnz     .Lhalf_step

    decq    %rbx
    jnz     .Ltime_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
