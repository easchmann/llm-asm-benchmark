    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 16
.LC0:
    .double 0.125
.LC1:
    .double 6.0

    .text

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    subq    $16, %rsp

    # Save arguments
    movq    %rdi, -32(%rbp)   # tsteps
    movq    %rsi, -40(%rbp)   # n
    movq    %rdx, -48(%rbp)   # A
    movq    %rcx, -56(%rbp)   # B

    # Load constants
    vmovapd .LC0, %xmm14      # 0.125
    vmovapd .LC1, %xmm15      # 6.0

    # Time step loop
    movq    -32(%rbp), %r12   # r12 = tsteps
    testq   %r12, %r12
    jle     .Ldone

.Ltstep:
    # Forward: src=A, dst=B
    movq    -48(%rbp), %rax   # src = A
    movq    -56(%rbp), %rcx   # dst = B
    call    .Lhalf_step

    # Backward: src=B, dst=A
    movq    -56(%rbp), %rax   # src = B
    movq    -48(%rbp), %rcx   # dst = A
    call    .Lhalf_step

    decq    %r12
    testq   %r12, %r12
    jg      .Ltstep

.Ldone:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .align 4
.Lhalf_step:
    # %rax = src, %rcx = dst
    movq    -40(%rbp), %r13   # r13 = n
    movq    %rax, %r14        # r14 = src
    movq    %rcx, %r15        # r15 = dst

    # Compute strides
    movq    %r13, %rax
    imulq   %r13, %rax
    leaq    (%rax, %rax, 1), %rax  # 3*n*n? No, we need n*n*8 for stride_i
    # Actually: stride_i = n*n*8, stride_j = n*8
    movq    %r13, %r8
    imulq   %r13, %r8
    imulq   $8, %r8              # r8 = stride_i = n*n*8
    leaq    (%r13, %r13, 1), %r9  # r9 = 2n? No, just n*8
    movq    %r13, %r9
    imulq   $8, %r9              # r9 = stride_j = n*8

    movq    %r13, %r11
    subq    $2, %r11             # r11 = n-2 (last interior index)

    # i loop: i = 1 to n-2
    movq    $1, %rdx             # rdx = i
.Li_loop:
    cmpq    %r11, %rdx
    jg      .Li_end

    # offset_i = i * stride_i
    movq    %rdx, %r10
    imulq   %r8, %r10            # r10 = i * stride_i

    # j loop: j = 1 to n-2
    movq    $1, %r12             # r12 = j
.Lj_loop:
    cmpq    %r11, %r12
    jg      .Lj_end

    # offset_ij = offset_i + j * stride_j
    movq    %r12, %rax
    imulq   %r9, %rax            # rax = j * stride_j
    addq    %r10, %rax           # rax = offset_ij

    # Base pointers for this (i, j)
    leaq    (%r14, %rax), %r10   # r10 = &src[i][j][0]
    leaq    (%r15, %rax), %r11   # r11 = &dst[i][j][0]

    # k loop: k = 1 to n-2
    movq    $1, %rdx             # rdx = k
.Lk_loop:
    cmpq    %r13, %rdx
    subq    $2, %r13             # temporarily n-2
    cmpq    %r13, %rdx
    jg      .Lk_end
    addq    $2, %r13             # restore n

    # Address of src[i][j][k]
    leaq    (%r10, %rdx, 8), %rax  # rax = &src[i][j][k]

    # Load center and neighbors
    vmovsd  (%rax), %xmm0         # center = A[i][j][k]
    vmovsd  -8(%rax), %xmm1       # k_left = A[i][j][k-1]
    vmovsd  8(%rax), %xmm2        # k_right = A[i][j][k+1]

    # i neighbors: stride_i = r8
    movq    %r8, %rcx
    negq    %rcx
    leaq    (%rax, %rcx), %rcx
    vmovsd  (%rcx), %xmm3         # i_prev = A[i-1][j][k]

    leaq    (%rax, %r8), %rcx
    vmovsd  (%rcx), %xmm4         # i_next = A[i+1][j][k]

    # j neighbors: stride_j = r9
    movq    %r9, %rcx
    negq    %rcx
    leaq    (%rax, %rcx), %rcx
    vmovsd  (%rcx), %xmm5         # j_prev = A[i][j-1][k]

    leaq    (%rax, %r9), %rcx
    vmovsd  (%rcx), %xmm6         # j_next = A[i][j+1][k]

    # Sum all 6 neighbors
    vaddsd  %xmm3, %xmm4, %xmm7   # xmm7 = i_prev + i_next
    vaddsd  %xmm5, %xmm6, %xmm8   # xmm8 = j_prev + j_next
    vaddsd  %xmm1, %xmm2, %xmm9   # xmm9 = k_left + k_right
    vaddsd  %xmm7, %xmm8, %xmm10  # xmm10 = (i_prev+i_next) + (j_prev+j_next)
    vaddsd  %xmm10, %xmm9, %xmm10 # xmm10 = sum of all 6 neighbors

    # Compute 6 * center
    vmulsd  %xmm15, %xmm0, %xmm11 # xmm11 = 6.0 * center

    # Laplacian = sum_6 - 6*center
    vsubsd  %xmm11, %xmm10, %xmm12 # xmm12 = laplacian

    # Scale by 0.125
    vmulsd  %xmm14, %xmm12, %xmm13 # xmm13 = 0.125 * laplacian

    # new = center + 0.125 * laplacian
    vaddsd  %xmm0, %xmm13, %xmm0   # xmm0 = new value

    # Store to dst[i][j][k]
    leaq    (%r11, %rdx, 8), %rcx
    vmovsd  %xmm0, (%rcx)

    incq    %rdx
    jmp     .Lk_loop

.Lk_end:
    incq    %r12
    jmp     .Lj_loop

.Lj_end:
    incq    %rdx
    jmp     .Li_loop

.Li_end:
    ret
