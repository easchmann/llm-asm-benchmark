# 3-D heat equation explicit stencil
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Memory layout: A and B are n x n x n, last index fastest:
#   index(i,j,k) = (i*n + j)*n + k
#
# Each step:
#   B = A + 0.125*(D_i A + D_j A + D_k A)
#   A = B + 0.125*(D_i B + D_j B + D_k B)
# Only interior (1..n-2) written.
#
# System V ABI:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

.section .rodata
.align 8
Lc0_125:  .double 0.125
Lc0_25:   .double 0.25

.text
.globl heat3d
.type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rbx

    # Save arguments
    movq    %rdi, %r15   # tsteps
    movq    %rsi, %r14   # n
    movq    %rdx, %r13   # A
    movq    %rcx, %r12   # B

    # If tsteps <= 0, return
    cmpq    $0, %r15
    jle     .Ldone

    # Preload constants
    vmovsd  Lc0_125(%rip), %xmm15  # 0.125
    vmovsd  Lc0_25(%rip),  %xmm14  # 0.25

.Ltstep_loop:
    # Update B from A
    # i from 1 to n-2
    movq    $1, %rax
.La_i_loop:
    leaq    -2(%r14), %r9
    movq    %r9, %r10
    decq    %r10              # upper bound for i is n-2, so i <= n-2
    cmpq    %r10, %rax
    jg      .Lb_from_a_done

    # j from 1 to n-2
    movq    $1, %rcx
.La_j_loop:
    cmpq    %r10, %rcx
    jg      .La_i_inc

    # k from 1 to n-2
    movq    $1, %r8
.La_k_loop:
    cmpq    %r10, %r8
    jg      .La_j_inc

    # Compute byte offset: ((i*n + j)*n + k) * 8
    # Precompute strides
    movq    %rax, %r11
    imulq   %r14, %r11        # i * n
    imulq   %r14, %r11        # i * n^2
    imulq   %r14, %rcx        # j * n (temporarily, we need to be careful)
    # Actually let's do it more carefully:
    movq    %rax, %r11
    imulq   %r14, %r11        # i * n
    imulq   %r14, %r11        # i * n^2
    # Now add j*n
    movq    %rcx, %r10
    imulq   %r14, %r10        # j * n
    addq    %r10, %r11        # i*n^2 + j*n
    addq    %r8, %r11         # + k
    shlq    $3, %r11          # * 8 -> byte offset

    # Load the 7 values needed for the stencil
    # A[i,j,k]
    vmovsd  (%r13, %r11), %xmm0

    # Strides in bytes
    # n^2 * 8 for i-stride
    # n * 8 for j-stride
    # 8 for k-stride

    # A[i+1,j,k]
    movq    %r11, %r10
    movq    %r14, %rax
    imulq   %r14, %rax        # n^2
    shlq    $3, %rax          # n^2 * 8
    addq    %r10, %rax        # base + n^2*8
    vmovsd  (%r13, %rax), %xmm1

    # A[i-1,j,k]
    movq    %r11, %r10
    movq    %r14, %rax
    imulq   %r14, %rax        # n^2
    shlq    $3, %rax          # n^2 * 8
    subq    %rax, %r10        # base - n^2*8
    vmovsd  (%r13, %r10), %xmm2

    # A[i,j+1,k]
    movq    %r11, %r10
    movq    %r14, %rax
    shlq    $3, %rax          # n * 8
    addq    %rax, %r10        # base + n*8
    vmovsd  (%r13, %r10), %xmm3

    # A[i,j-1,k]
    movq    %r11, %r10
    movq    %r14, %rax
    shlq    $3, %rax          # n * 8
    subq    %rax, %r10        # base - n*8
    vmovsd  (%r13, %r10), %xmm4

    # A[i,j,k+1]
    leaq    8(%r11), %r10
    vmovsd  (%r13, %r10), %xmm5

    # A[i,j,k-1]
    leaq    -8(%r11), %r10
    vmovsd  (%r13, %r10), %xmm6

    # Compute: neighbors_sum = A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1]
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm7

    # result = 0.125 * neighbors_sum + 0.25 * center
    vmulsd  %xmm15, %xmm7, %xmm7    # 0.125 * neighbors_sum
    vmulsd  %xmm14, %xmm0, %xmm0    # 0.25 * center
    vaddsd  %xmm0, %xmm7, %xmm7

    # Store to B[i,j,k]
    vmovsd  %xmm7, (%r12, %r11)

    addq    $1, %r8
    jmp     .La_k_loop

.La_j_inc:
    addq    $1, %rcx
    cmpq    %r10, %rcx
    jle     .La_j_loop
.La_i_inc:
    addq    $1, %rax
    cmpq    %r10, %rax
    jle     .La_i_loop

.Lb_from_a_done:
    # Update A from B
    movq    $1, %rax
.Lb_i_loop:
    leaq    -2(%r14), %r9
    movq    %r9, %r10
    decq    %r10              # upper bound for i is n-2
    cmpq    %r10, %rax
    jg      .Lstep_done

    # j from 1 to n-2
    movq    $1, %rcx
.Lb_j_loop:
    cmpq    %r10, %rcx
    jg      .Lb_i_inc

    # k from 1 to n-2
    movq    $1, %r8
.Lb_k_loop:
    cmpq    %r10, %r8
    jg      .Lb_j_inc

    # Compute byte offset: ((i*n + j)*n + k) * 8
    movq    %rax, %r11
    imulq   %r14, %r11        # i * n
    imulq   %r14, %r11        # i * n^2
    movq    %rcx, %r10
    imulq   %r14, %r10        # j * n
    addq    %r10, %r11        # i*n^2 + j*n
    addq    %r8, %r11         # + k
    shlq    $3, %r11          # * 8 -> byte offset

    # Load from B
    vmovsd  (%r12, %r11), %xmm0

    # B[i+1,j,k]
    movq    %r11, %r10
    movq    %r14, %rax
    imulq   %r14, %rax        # n^2
    shlq    $3, %rax          # n^2 * 8
    addq    %r10, %rax        # base + n^2*8
    vmovsd  (%r12, %rax), %xmm1

    # B[i-1,j,k]
    movq    %r11, %r10
    movq    %r14, %rax
    imulq   %r14, %rax        # n^2
    shlq    $3, %rax          # n^2 * 8
    subq    %rax, %r10        # base - n^2*8
    vmovsd  (%r12, %r10), %xmm2

    # B[i,j+1,k]
    movq    %r11, %r10
    movq    %r14, %rax
    shlq    $3, %rax          # n * 8
    addq    %rax, %r10        # base + n*8
    vmovsd  (%r12, %r10), %xmm3

    # B[i,j-1,k]
    movq    %r11, %r10
    movq    %r14, %rax
    shlq    $3, %rax          # n * 8
    subq    %rax, %r10        # base - n*8
    vmovsd  (%r12, %r10), %xmm4

    # B[i,j,k+1]
    leaq    8(%r11), %r10
    vmovsd  (%r12, %r10), %xmm5

    # B[i,j,k-1]
    leaq    -8(%r11), %r10
    vmovsd  (%r12, %r10), %xmm6

    # Compute
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm7

    vmulsd  %xmm15, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7

    # Store to A[i,j,k]
    vmovsd  %xmm7, (%r13, %r11)

    addq    $1, %r8
    jmp     .Lb_k_loop

.Lb_j_inc:
    addq    $1, %rcx
    cmpq    %r10, %rcx
    jle     .Lb_j_loop
.Lb_i_inc:
    addq    $1, %rax
    cmpq    %r10, %rax
    jle     .Lb_i_loop

.Lstep_done:
    decq    %r15
    jg      .Ltstep_loop

.Ldone:
    vzeroupper
    popq    %rbx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size heat3d, .-heat3d
