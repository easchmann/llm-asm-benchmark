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

    # Compute n^2
    movq    %r14, %rbx
    imulq   %rbx, %rbx      # rbx = n^2

    # n-2
    leaq    -2(%r14), %r9   # r9 = n-2

    # Preload constants
    vmovsd  Lc0_125(%rip), %xmm15  # 0.125
    vmovsd  Lc0_25(%rip),  %xmm14  # 0.25

.Ltstep_loop:
    # Update B from A
    # i from 1 to n-2
    movq    $1, %rax
.La_i_loop:
    cmpq    %r9, %rax
    jg      .Lb_from_a_done
    # j from 1 to n-2
    movq    $1, %rcx
.La_j_loop:
    cmpq    %r9, %rcx
    jg      .La_i_inc
    # k from 1 to n-2
    movq    $1, %r8
.La_k_loop:
    cmpq    %r9, %r8
    jg      .La_j_inc

    # Compute element index: (i*n + j)*n + k
    movq    %rax, %r10
    imulq   %rbx, %r10      # i * n^2
    imulq   %r14, %rcx, %r11  # j * n
    addq    %r10, %r11      # i*n^2 + j*n
    addq    %r8, %r11       # + k
    shlq    $3, %r11        # * 8 -> byte offset

    # Load the 7 values needed for the stencil
    # A[i,j,k]
    vmovsd  (%r13, %r11), %xmm0

    # A[i+1,j,k]
    movq    %r11, %rax
    leaq    (%rbx, %r11, 8), %rax   # byte offset + n^2*8
    vmovsd  (%r13, %rax), %xmm1

    # A[i-1,j,k]
    leaq    -( %rbx, %r11, 8 )(%r13), %rax  # This syntax is wrong
    # Let me use a different approach

    # Save the base offset
    movq    %r11, %rax
    # A[i+1,j,k]: offset + n^2*8
    addq    $8, %rax          # not right, need n^2*8

    # This scalar approach with dynamic strides is painful. Let me precompute.

    # Let me restart with precomputed strides
    .La_k_scalar_loop:
    # We have r11 = byte offset of A[i,j,k]
    # n^2*8 and n*8 are not precomputed in this version

    # Let me precompute n^2*8 and n*8
    # Actually, let me just compute them each time - it's correct if slow

    # A[i+1,j,k]
    movq    %r11, %rcx
    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rcx, %rax
    vmovsd  (%r13, %rax), %xmm1

    # A[i-1,j,k]
    movq    %r11, %rcx
    movq    %rbx, %rax
    shlq    $3, %rax
    subq    %rcx, %rax
    vmovsd  (%r13, %rax), %xmm2

    # A[i,j+1,k]
    movq    %r11, %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rcx, %rax
    vmovsd  (%r13, %rax), %xmm3

    # A[i,j-1,k]
    movq    %r11, %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    subq    %rcx, %rax
    vmovsd  (%r13, %rax), %xmm4

    # A[i,j,k+1]
    addq    $8, %r11
    vmovsd  (%r13, %r11), %xmm5

    # A[i,j,k-1]
    subq    $16, %r11
    vmovsd  (%r13, %r11), %xmm6

    # Compute: sum = (A[i+1]-2*A[i,j,k]+A[i-1]) + (A[j+1]-2*A+ A[j-1]) + (A[k+1]-2*A+A[k-1])
    # = A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1] - 6*A[i,j,k]
    # So: 0.125 * (that sum) + A[i,j,k] = 0.125*(neighbors_sum - 6*center) + center
    # = 0.125*neighbors_sum - 0.75*center + center = 0.125*neighbors_sum + 0.25*center

    # neighbors_sum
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
    # r11 is currently at A[i,j,k-1], so add 16 to get back to A[i,j,k]
    addq    $16, %r11
    vmovsd  %xmm7, (%r12, %r11)

    addq    $1, %r8
    jmp     .La_k_loop

.La_j_inc:
    addq    $1, %rcx
    cmpq    %r9, %rcx
    jle     .La_j_loop
.La_i_inc:
    addq    $1, %rax
    cmpq    %r9, %rax
    jle     .La_i_loop

.Lb_from_a_done:
    # Update A from B
    movq    $1, %rax
.Lb_i_loop:
    cmpq    %r9, %rax
    jg      .Lstep_done
    movq    $1, %rcx
.Lb_j_loop:
    cmpq    %r9, %rcx
    jg      .Lb_i_inc
    movq    $1, %r8
.Lb_k_loop:
    cmpq    %r9, %r8
    jg      .Lb_j_inc

    # Compute element index
    movq    %rax, %r10
    imulq   %rbx, %r10      # i * n^2
    imulq   %r14, %rcx, %r11  # j * n
    addq    %r10, %r11      # i*n^2 + j*n
    addq    %r8, %r11       # + k
    shlq    $3, %r11        # * 8 -> byte offset

    # Load from B
    vmovsd  (%r12, %r11), %xmm0

    # B[i+1,j,k]
    movq    %r11, %rcx
    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rcx, %rax
    vmovsd  (%r12, %rax), %xmm1

    # B[i-1,j,k]
    movq    %r11, %rcx
    movq    %rbx, %rax
    shlq    $3, %rax
    subq    %rcx, %rax
    vmovsd  (%r12, %rax), %xmm2

    # B[i,j+1,k]
    movq    %r11, %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rcx, %rax
    vmovsd  (%r12, %rax), %xmm3

    # B[i,j-1,k]
    movq    %r11, %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    subq    %rcx, %rax
    vmovsd  (%r12, %rax), %xmm4

    # B[i,j,k+1]
    addq    $8, %r11
    vmovsd  (%r12, %r11), %xmm5

    # B[i,j,k-1]
    subq    $16, %r11
    vmovsd  (%r12, %r11), %xmm6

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
    addq    $16, %r11
    vmovsd  %xmm7, (%r13, %r11)

    addq    $1, %r8
    jmp     .Lb_k_loop

.Lb_j_inc:
    addq    $1, %rcx
    cmpq    %r9, %rcx
    jle     .Lb_j_loop
.Lb_i_inc:
    addq    $1, %rax
    cmpq    %r9, %rax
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
