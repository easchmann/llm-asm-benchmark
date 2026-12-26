.section .text
.global jacobi1d
.type jacobi1d, @function
.align 16

jacobi1d:
    # void jacobi1d(long tsteps, long n, double *A, double *B)
    # RDI = tsteps, RSI = n, RDX = A, RCX = B

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A base
    movq    %rcx, %r13        # B base

    # Broadcast 1.0/3.0 to YMM0
    vmovsd  .LC_inv3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    testq   %r15, %r15
    jle     .L_return

.L_time_loop:
    # ============================================================
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0  for i=1..n-2
    # ============================================================
    movq    %r14, %rax
    subq    $5, %rax              # n-5
    cmpq    $1, %rax
    jl      .L_step1_scalar_only  # n < 6, no full vector iteration

    # Vector loop: processes 4 elements per iteration (i, i+1, i+2, i+3)
    # Valid while i <= n-5  <=> store address <= B + (n-4)*8
    leaq    (%r12), %rsi          # &A[0] (source base for A[i-1])
    leaq    8(%r13), %rdi         # &B[1] (dest base for B[i])
    leaq    (%r13,%r14,8), %rbp   # B + n*8
    subq    $32, %rbp             # B + (n-4)*8 (max vector store address)

.L_step1_vec:
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vmovupd 16(%rsi), %ymm3

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi             # Next A[i-1] (i += 4)
    addq    $32, %rdi             # Next B[i]
    cmpq    %rbp, %rdi
    jle     .L_step1_vec

    # Scalar tail for remaining i
.L_step1_scalar:
    leaq    (%r13,%r14,8), %rax
    subq    $16, %rax             # &B[n-2] (last valid store)
    cmpq    %rax, %rdi
    jg      .L_step1_done

    vmovsd  (%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  16(%rsi), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    jmp     .L_step1_scalar

.L_step1_scalar_only:
    # Pure scalar for n < 6
    movq    %r12, %rsi
    leaq    8(%r13), %rdi
    leaq    (%r13,%r14,8), %rax
    subq    $16, %rax
.L_step1_s_loop:
    cmpq    %rax, %rdi
    jg      .L_step1_done
    vmovsd  (%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  16(%rsi), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    jmp     .L_step1_s_loop

.L_step1_done:

    # ============================================================
    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0  for i=1..n-2
    # ============================================================
    movq    %r14, %rax
    subq    $5, %rax
    cmpq    $1, %rax
    jl      .L_step2_scalar_only

    leaq    (%r13), %rsi          # &B[0]
    leaq    8(%r12), %rdi         # &A[1]
    leaq    (%r12,%r14,8), %rbp   # A + n*8
    subq    $32, %rbp             # A + (n-4)*8

.L_step2_vec:
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vmovupd 16(%rsi), %ymm3

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    cmpq    %rbp, %rdi
    jle     .L_step2_vec

.L_step2_scalar:
    leaq    (%r12,%r14,8), %rax
    subq    $16, %rax             # &A[n-2]
    cmpq    %rax, %rdi
    jg      .L_step2_done

    vmovsd  (%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  16(%rsi), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    jmp     .L_step2_scalar

.L_step2_scalar_only:
    movq    %r13, %rsi
    leaq    8(%r12), %rdi
    leaq    (%r12,%r14,8), %rax
    subq    $16, %rax
.L_step2_s_loop:
    cmpq    %rax, %rdi
    jg      .L_step2_done
    vmovsd  (%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  16(%rsi), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    jmp     .L_step2_s_loop

.L_step2_done:

    decq    %r15
    jne     .L_time_loop

.L_return:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.LC_inv3:
    .long 0x55555555
    .long 0x3FD55555      # 1.0/3.0 as double (0x3FD5555555555555)
