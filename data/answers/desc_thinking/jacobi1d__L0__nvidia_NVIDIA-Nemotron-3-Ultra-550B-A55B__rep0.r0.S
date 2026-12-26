.section .rodata
.align 32
one_third:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %rbx        # tsteps
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Compute n_vec = (n-2)/4, n_rem = (n-2)%4
    leaq    -2(%rbp), %rax    # n-2
    movq    %rax, %r14        # save n-2 temporarily
    xorq    %rdx, %rdx
    movq    $4, %r15
    divq    %r15              # rax = (n-2)/4, rdx = (n-2)%4
    movq    %rax, %r15        # n_vec (vector count)
    movq    %rdx, %r14        # n_rem (remainder count)

    # Byte limit for vector loop: n_vec * 32
    movq    %r15, %r8
    shlq    $5, %r8           # r8 = n_vec * 32

    # Load constant 1/3 into ymm3
    vmovupd one_third(%rip), %ymm3

    # Time step loop
.L_tstep_loop:
    # ---------- Loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
    # src = A (r12), dst = B+1 (r13 + 8)
    leaq    8(%r13), %rdi     # dst = B + 1 (first element to write)
    movq    %r12, %rsi        # src = A
    xorq    %rax, %rax        # byte offset = 0
    testq   %r15, %r15
    je      .L_vec_done_1

.L_vec_loop_1:
    vmovupd (%rsi,%rax), %ymm0        # A[i-1 .. i+2]
    vmovupd 8(%rsi,%rax), %ymm1       # A[i .. i+3]
    vmovupd 16(%rsi,%rax), %ymm2      # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)        # store to B[i .. i+3]
    addq    $32, %rax
    cmpq    %r8, %rax
    jne     .L_vec_loop_1

.L_vec_done_1:
    # Remainder loop for A->B (scalar)
    testq   %r14, %r14
    je      .L_rem_done_1
    # rax now holds n_vec*32 (== r8), which is the byte offset for the first remainder element
    movq    %rax, %rcx        # byte offset
    xorq    %rdx, %rdx        # remainder index
.L_rem_loop_1:
    vmovsd  (%r12,%rcx), %xmm0        # A[i-1]
    vmovsd  8(%r12,%rcx), %xmm1       # A[i]
    vmovsd  16(%r12,%rcx), %xmm2      # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0       # xmm3 low 64 bits = 1/3
    vmovsd  %xmm0, (%rdi,%rcx)        # store to B[i]
    addq    $8, %rcx
    incq    %rdx
    cmpq    %r14, %rdx
    jne     .L_rem_loop_1

.L_rem_done_1:

    # ---------- Loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
    # src = B (r13), dst = A+1 (r12 + 8)
    leaq    8(%r12), %rdi     # dst = A + 1
    movq    %r13, %rsi        # src = B
    xorq    %rax, %rax
    testq   %r15, %r15
    je      .L_vec_done_2

.L_vec_loop_2:
    vmovupd (%rsi,%rax), %ymm0
    vmovupd 8(%rsi,%rax), %ymm1
    vmovupd 16(%rsi,%rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    addq    $32, %rax
    cmpq    %r8, %rax
    jne     .L_vec_loop_2

.L_vec_done_2:
    testq   %r14, %r14
    je      .L_rem_done_2
    movq    %rax, %rcx
    xorq    %rdx, %rdx
.L_rem_loop_2:
    vmovsd  (%r13,%rcx), %xmm0
    vmovsd  8(%r13,%rcx), %xmm1
    vmovsd  16(%r13,%rcx), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    incq    %rdx
    cmpq    %r14, %rdx
    jne     .L_rem_loop_2

.L_rem_done_2:

    # Next time step
    decq    %rbx
    jnz     .L_tstep_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
