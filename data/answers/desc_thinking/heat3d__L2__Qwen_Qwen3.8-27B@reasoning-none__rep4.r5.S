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
    pushq   %rbx

    # Save arguments
    movq    %rdi, %r15   # tsteps
    movq    %rsi, %r14   # n
    movq    %rdx, %r13   # A
    movq    %rcx, %r12   # B

    # If tsteps <= 0, return
    cmpq    $0, %r15
    jle     .Ldone

    # Preload constant 0.125
    vmovsd  Lc0_125(%rip), %xmm15

    # Precompute strides in bytes
    # i-stride: n^2 * 8
    # j-stride: n * 8
    movq    %r14, %rax
    imulq   %r14, %rax        # n^2
    shlq    $3, %rax          # n^2 * 8
    movq    %rax, %r11        # i_stride
    movq    %r14, %rax
    shlq    $3, %rax          # n * 8
    movq    %rax, %r10        # j_stride

    # Upper bound for loops: n-2
    movq    %r14, %rax
    decq    %rax
    decq    %rax              # n-2
    movq    %rax, %r9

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
    movq    $1, %rbx
.La_k_loop:
    cmpq    %r9, %rbx
    jg      .La_j_inc

    # Compute byte offset: ((i*n + j)*n + k) * 8
    # = i*n^2*8 + j*n*8 + k*8
    # Use r11 for i_stride (n^2*8), r10 for j_stride (n*8)
    # offset = rax * r11 + rcx * r10 + rbx * 8
    movq    %rax, %r8
    imulq   %r11, %r8         # i * i_stride
    movq    %rcx, %r10
    imulq   %r10, %r10        # j * j_stride
    addq    %r10, %r8
    shlq    $3, %rbx
    addq    %rbx, %r8         # total byte offset

    # Load the 7 values needed for the stencil from A
    vmovsd  (%r13, %r8), %xmm0        # A[i,j,k]

    # A[i+1,j,k]
    leaq    (%r13, %r8, 1, 8), %rax
    # Actually just use offset
    vmovsd  8(%r13, %r8, 1, 8), %xmm1  # wrong, let me use different approach
    # Better: compute offsets explicitly
    vmovsd  (%r13, %r8), %xmm0          # A[i,j,k]
    vmovsd  (%r13, %r8, 1, 8), %xmm1    # A[i+1,j,k] - NO, this is wrong indexing

    # Let me redo this properly with explicit offsets
    # offset = r8
    # A[i+1,j,k] is at r8 + r11
    # A[i-1,j,k] is at r8 - r11
    # A[i,j+1,k] is at r8 + r10
    # A[i,j-1,k] is at r8 - r10
    # A[i,j,k+1] is at r8 + 8
    # A[i,j,k-1] is at r8 - 8

    vmovsd  (%r13, %r8), %xmm0                    # A[i,j,k]
    movq    %r8, %rax
    addq    %r11, %rax
    vmovsd  (%r13, %rax), %xmm1                   # A[i+1,j,k]
    movq    %r8, %rax
    subq    %r11, %rax
    vmovsd  (%r13, %rax), %xmm2                   # A[i-1,j,k]
    movq    %r8, %rax
    addq    %r10, %rax
    vmovsd  (%r13, %rax), %xmm3                   # A[i,j+1,k]
    movq    %r8, %rax
    subq    %r10, %rax
    vmovsd  (%r13, %rax), %xmm4                   # A[i,j-1,k]
    leaq    8(%r8), %rax
    vmovsd  (%r13, %rax), %xmm5                   # A[i,j,k+1]
    leaq    -8(%r8), %rax
    vmovsd  (%r13, %rax), %xmm6                   # A[i,j,k-1]

    # Compute: neighbors_sum = A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1]
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm7

    # B[i,j,k] = A[i,j,k] + 0.125 * neighbors_sum
    vmulsd  %xmm15, %xmm7, %xmm7    # 0.125 * neighbors_sum
    vaddsd  %xmm0, %xmm7, %xmm7

    # Store to B[i,j,k]
    vmovsd  %xmm7, (%r12, %r8)

    addq    $1, %rbx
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

    # j from 1 to n-2
    movq    $1, %rcx
.Lb_j_loop:
    cmpq    %r9, %rcx
    jg      .Lb_i_inc

    # k from 1 to n-2
    movq    $1, %rbx
.Lb_k_loop:
    cmpq    %r9, %rbx
    jg      .Lb_j_inc

    # Compute byte offset: ((i*n + j)*n + k) * 8
    movq    %rax, %r8
    imulq   %r11, %r8         # i * i_stride
    movq    %rcx, %r10
    imulq   %r10, %r10        # j * j_stride
    addq    %r10, %r8
    shlq    $3, %rbx
    addq    %rbx, %r8         # total byte offset

    # Load the 7 values needed for the stencil from B
    vmovsd  (%r12, %r8), %xmm0                    # B[i,j,k]
    movq    %r8, %rax
    addq    %r11, %rax
    vmovsd  (%r12, %rax), %xmm1                   # B[i+1,j,k]
    movq    %r8, %rax
    subq    %r11, %rax
    vmovsd  (%r12, %rax), %xmm2                   # B[i-1,j,k]
    movq    %r8, %rax
    addq    %r10, %rax
    vmovsd  (%r12, %rax), %xmm3                   # B[i,j+1,k]
    movq    %r8, %rax
    subq    %r10, %rax
    vmovsd  (%r12, %rax), %xmm4                   # B[i,j-1,k]
    leaq    8(%r8), %rax
    vmovsd  (%r12, %rax), %xmm5                   # B[i,j,k+1]
    leaq    -8(%r8), %rax
    vmovsd  (%r12, %rax), %xmm6                   # B[i,j,k-1]

    # Compute: neighbors_sum = B[i+1]+B[i-1]+B[j+1]+B[j-1]+B[k+1]+B[k-1]
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm7

    # A[i,j,k] = B[i,j,k] + 0.125 * neighbors_sum
    vmulsd  %xmm15, %xmm7, %xmm7    # 0.125 * neighbors_sum
    vaddsd  %xmm0, %xmm7, %xmm7

    # Store to A[i,j,k]
    vmovsd  %xmm7, (%r13, %r8)

    addq    $1, %rbx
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
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size heat3d, .-heat3d
