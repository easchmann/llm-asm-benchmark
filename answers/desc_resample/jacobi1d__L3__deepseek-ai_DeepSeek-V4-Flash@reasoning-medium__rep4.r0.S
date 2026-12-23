    .section .rodata
    .align 8
.L1over3:
    .double 0.33333333333333331

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers and align stack
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments in callee-saved registers
    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Load 1/3 into SIMD registers
    vbroadcastsd .L1over3(%rip), %ymm4
    movsd    .L1over3(%rip), %xmm5

    # Outer loop over tsteps
    testq   %r12, %r12
    jle     .L_exit
.L_outer_loop:

    # ---- Update B from A ----
    # for i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq    %r14, %r10      # source: A
    movq    %r15, %r11      # dest:   B
    movq    $1, %r8         # i = 1

    # vectorised loop while i <= n-5
    movq    %r13, %r9
    subq    $5, %r9         # n-5
    cmpq    %r8, %r9
    jl      .L_B_scalar_start

.L_B_vector_loop:
    # center A[i .. i+3]
    vmovupd (%r10,%r8,8), %ymm0
    # left  A[i-1 .. i+2]
    leaq    -1(%r8), %rdx
    vmovupd (%r10,%rdx,8), %ymm1
    # right A[i+1 .. i+4]
    leaq    1(%r8), %rdx
    vmovupd (%r10,%rdx,8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r8,8)

    addq    $4, %r8
    cmpq    %r9, %r8
    jle     .L_B_vector_loop
    jmp     .L_B_scalar_start

.L_B_scalar_start:
    # scalar cleanup for remaining interior elements
    movq    %r13, %r9
    subq    $2, %r9         # n-2
.L_B_scalar_loop:
    cmpq    %r9, %r8
    jg      .L_B_done
    movsd   (%r10,%r8,8), %xmm0    # A[i]
    movsd   -8(%r10,%r8,8), %xmm1  # A[i-1]
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r8,8), %xmm1   # A[i+1]
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%r11,%r8,8)    # B[i]
    incq    %r8
    jmp     .L_B_scalar_loop
.L_B_done:

    # ---- Update A from B ----
    # for i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq    %r15, %r10      # source: B
    movq    %r14, %r11      # dest:   A
    movq    $1, %r8         # i = 1

    # vectorised loop while i <= n-5
    movq    %r13, %r9
    subq    $5, %r9
    cmpq    %r8, %r9
    jl      .L_A_scalar_start

.L_A_vector_loop:
    vmovupd (%r10,%r8,8), %ymm0
    leaq    -1(%r8), %rdx
    vmovupd (%r10,%rdx,8), %ymm1
    leaq    1(%r8), %rdx
    vmovupd (%r10,%rdx,8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r8,8)

    addq    $4, %r8
    cmpq    %r9, %r8
    jle     .L_A_vector_loop
    jmp     .L_A_scalar_start

.L_A_scalar_start:
    movq    %r13, %r9
    subq    $2, %r9
.L_A_scalar_loop:
    cmpq    %r9, %r8
    jg      .L_A_done
    movsd   (%r10,%r8,8), %xmm0
    movsd   -8(%r10,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    incq    %r8
    jmp     .L_A_scalar_loop
.L_A_done:

    # Decrement tsteps and loop
    decq    %r12
    jnz     .L_outer_loop

.L_exit:
    vzeroupper

    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   jacobi1d, .-jacobi1d
