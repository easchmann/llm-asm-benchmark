    .section .rodata
    .p2align 5
.LC_eighth:
    .double 0.125, 0.125, 0.125, 0.125

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = input array, r13 = output array for the current half-step.
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %rsi, %r14                 # n
    leaq    (%rdi,%rdi), %rbp           # two half-steps per time step

    # Strides in bytes.
    movq    %r14, %r15
    shlq    $3, %r15                    # row stride: 8*n
    movq    %r14, %rbx
    imulq   %r14, %rbx
    shlq    $3, %rbx                    # plane stride: 8*n*n

    movq    %r15, %r10
    negq    %r10                        # negative row stride
    movq    %rbx, %r11
    negq    %r11                        # negative plane stride

    # After finishing all rows of one plane, this adjustment moves
    # (i,n-1,1) to (i+1,1,1).
    leaq    -2(%r14), %rax
    imulq   %r15, %rax                  # (n-2)*row_stride
    movq    %rbx, %rdx
    subq    %rax, %rdx

.Lhalf_step:
    # Start at (1,1,1).
    leaq    8(%rbx,%r15), %rax
    leaq    (%r12,%rax), %rsi           # input pointer
    leaq    (%r13,%rax), %rdi           # output pointer

    leaq    -2(%r14), %r8               # interior i count

.Li_loop:
    leaq    -2(%r14), %r9               # interior j count

.Lj_loop:
    leaq    -2(%r14), %rcx              # interior k values remaining

.Lvector_test:
    cmpq    $4, %rcx
    jb      .Lscalar_test

    # Four adjacent k values.  ymm0 is the accumulator and ymm3
    # holds twice the original center values.
    vmovupd (%rsi), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm3

    # i-direction second difference.
    vmovupd (%rsi,%rbx), %ymm1
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rsi,%r11), %ymm1, %ymm1
    vmulpd  .LC_eighth(%rip), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # j-direction second difference.
    vmovupd (%rsi,%r15), %ymm1
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rsi,%r10), %ymm1, %ymm1
    vmulpd  .LC_eighth(%rip), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # k-direction second difference.
    vmovupd 8(%rsi), %ymm1
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  -8(%rsi), %ymm1, %ymm1
    vmulpd  .LC_eighth(%rip), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lvector_test

.Lscalar_test:
    testq   %rcx, %rcx
    jz      .Lrow_done

.Lscalar_loop:
    vmovsd  (%rsi), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm3

    vmovsd  (%rsi,%rbx), %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rsi,%r11), %xmm1, %xmm1
    vmulsd  .LC_eighth(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rsi,%r15), %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rsi,%r10), %xmm1, %xmm1
    vmulsd  .LC_eighth(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  8(%rsi), %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1
    vaddsd  -8(%rsi), %xmm1, %xmm1
    vmulsd  .LC_eighth(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lscalar_loop

.Lrow_done:
    # The processed interiors plus the two k boundaries occupy one
    # complete row: 8*(n-2) + 16 == 8*n bytes.
    addq    $16, %rsi
    addq    $16, %rdi
    decq    %r9
    jnz     .Lj_loop

    addq    %rdx, %rsi
    addq    %rdx, %rdi
    decq    %r8
    jnz     .Li_loop

    # The next half-step reads the array just written.
    xchgq   %r12, %r13
    decq    %rbp
    jnz     .Lhalf_step

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
