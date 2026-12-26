    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V args: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx
#
# Runs tsteps Jacqueline stencil passes. Each pass reads one array fully and
# writes the other, then they swap roles.

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # tsteps
    movq    %rsi, %r15          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    testq   %r14, %r14
    jle     .Ldone
    cmpq    $3, %r15
    jl      .Ldone

    # row_len_bytes = n * 8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r8           # r8 stays = row_len_bytes for the whole function

    # Constant 0.2 in ymm7
    vmovsd  .Lc02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm7

.Lts_loop:
    # ---- Pass 1: A -> B ----
    # for i in 1..n-2:
    #   for j in 1..n-2 vectorized:
    #     B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
    movq    $1, %rbx                # i
.Lp1_i:
    movq    %r15, %rax
    subq    $2, %rax
    cmpq    %rax, %rbx
    jg      .Lp1_done

    # Compute row pointers for A
    movq    %rbx, %rax
    imulq   %r15, %rax              # i*n
    leaq    (%r12, %rax, 8), %r10   # A[i] base
    movq    %r10, %rsi
    subq    %r8, %rsi               # A[i-1] base
    leaq    (%r10, %r8), %r9        # A[i+1] base  (r8 = row_len_bytes)

    # B[i] base
    leaq    (%r13, %rax, 8), %rdi   # B[i] base

    # Vectorized j loop: j = 1, process 4 at a time while j+3 <= n-2
    movq    %r15, %r11
    subq    $2, %r11                # r11 = n-2
    movq    $1, %rcx                # j

.Lp1_jvec:
    # check if at least 4 remain: j + 3 <= n-2
    movq    %rcx, %rax
    addq    $3, %rax
    cmpq    %r11, %rax
    jg      .Lp1_jscalar

    # A[i][j-1 .. j+2]
    leaq    -8(%r10, %rcx, 8), %rdx
    vmovupd (%rdx), %ymm0
    # A[i][j .. j+3]
    vmovupd (%r10, %rcx, 8), %ymm1
    # A[i][j+1 .. j+4]
    leaq    8(%r10, %rcx, 8), %rdx
    vmovupd (%rdx), %ymm2
    # A[i-1][j..j+3]
    vmovupd (%rsi, %rcx, 8), %ymm3
    # A[i+1][j..j+3]
    vmovupd (%r9, %rcx, 8), %ymm4

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm5
    vmulpd  %ymm7, %ymm5, %ymm5

    vmovupd %ymm5, (%rdi, %rcx, 8)

    addq    $4, %rcx
    jmp     .Lp1_jvec

.Lp1_jscalar:
    cmpq    %r11, %rcx
    jg      .Lp1_i_next

    # Scalar computation
    leaq    -8(%r10, %rcx, 8), %rdx
    vmovsd  (%rdx), %xmm0           # A[i][j-1]
    vmovsd  (%r10, %rcx, 8), %xmm1  # A[i][j]
    leaq    8(%r10, %rcx, 8), %rdx
    vmovsd  (%rdx), %xmm2           # A[i][j+1]
    vmovsd  (%rsi, %rcx, 8), %xmm3  # A[i-1][j]
    vmovsd  (%r9, %rcx, 8), %xmm4   # A[i+1][j]

    vaddsd  %xmm0, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm5
    vmulsd  .Lc02(%rip), %xmm5, %xmm5

    vmovsd  %xmm5, (%rdi, %rcx, 8)

    incq    %rcx
    jmp     .Lp1_jscalar

.Lp1_i_next:
    incq    %rbx
    jmp     .Lp1_i

.Lp1_done:

    # ---- Pass 2: B -> A ----
    # Same structure but reading B, writing A
    movq    $1, %rbx                # i
.Lp2_i:
    movq    %r15, %rax
    subq    $2, %rax
    cmpq    %rax, %rbx
    jg      .Lp2_done

    movq    %rbx, %rax
    imulq   %r15, %rax              # i*n
    leaq    (%r13, %rax, 8), %r10   # B[i] base
    movq    %r10, %rsi
    subq    %r8, %rsi               # B[i-1] base
    leaq    (%r10, %r8), %r9        # B[i+1] base

    leaq    (%r12, %rax, 8), %rdi   # A[i] base

    movq    %r15, %r11
    subq    $2, %r11
    movq    $1, %rcx                # j

.Lp2_jvec:
    movq    %rcx, %rax
    addq    $3, %rax
    cmpq    %r11, %rax
    jg      .Lp2_jscalar

    leaq    -8(%r10, %rcx, 8), %rdx
    vmovupd (%rdx), %ymm0
    vmovupd (%r10, %rcx, 8), %ymm1
    leaq    8(%r10, %rcx, 8), %rdx
    vmovupd (%rdx), %ymm2
    vmovupd (%rsi, %rcx, 8), %ymm3
    vmovupd (%r9, %rcx, 8), %ymm4

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm5
    vmulpd  %ymm7, %ymm5, %ymm5

    vmovupd %ymm5, (%rdi, %rcx, 8)

    addq    $4, %rcx
    jmp     .Lp2_jvec

.Lp2_jscalar:
    cmpq    %r11, %rcx
    jg      .Lp2_i_next

    leaq    -8(%r10, %rcx, 8), %rdx
    vmovsd  (%rdx), %xmm0
    vmovsd  (%r10, %rcx, 8), %xmm1
    leaq    8(%r10, %rcx, 8), %rdx
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rsi, %rcx, 8), %xmm3
    vmovsd  (%r9, %rcx, 8), %xmm4

    vaddsd  %xmm0, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm5
    vmulsd  .Lc02(%rip), %xmm5, %xmm5

    vmovsd  %xmm5, (%rdi, %rcx, 8)

    incq    %rcx
    jmp     .Lp2_jscalar

.Lp2_i_next:
    incq    %rbx
    jmp     .Lp2_i

.Lp2_done:

    decq    %r14
    jg      .Lts_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 32
.Lc02:
    .double 0.2
