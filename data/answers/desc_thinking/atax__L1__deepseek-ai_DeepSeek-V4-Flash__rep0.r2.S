.globl atax
.text

atax:
    # System V calling convention:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %rbp      # m
    movq    %rsi, %rbx      # n
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # x
    movq    %r8,  %r14      # y
    movq    %r9,  %r15      # tmp

    # Zero out y: y[j] = 0 for j = 0..n-1
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lzero_y_done
    # Vectorized zeroing (4 doubles at a time)
    movq    %rbx, %r8
    shrq    $2, %r8         # number of 4-double groups
    shlq    $5, %r8         # bytes
    xorl    %eax, %eax
.Lzero_y_loop:
    vpxor   %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax)
    addq    $32, %rax
    cmpq    %r8, %rax
    jl      .Lzero_y_loop
    # Handle remaining elements (< 4 doubles)
    shrq    $3, %rax         # convert bytes to elements done
    movq    %rbx, %r8
    andq    $3, %r8
    xorl    %ecx, %ecx
.Lzero_y_rem:
    cmpq    %r8, %rcx
    jge     .Lzero_y_done
    movl    $0, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Lzero_y_rem
.Lzero_y_done:

    # Main loop over rows i = 0..m-1
    xorl    %r8d, %r8d      # row index i
.Lrow_loop:
    cmpq    %rbp, %r8
    jge     .Ldone

    # Compute tmp[i] = sum_j A[i*n+j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator
    movq    %r8, %rax
    imulq   %rbx, %rax             # i*n
    leaq    (%r12,%rax,8), %r9     # pointer to row start in A
    movq    %r13, %r10             # x pointer
    movq    %rbx, %rcx             # n
    shrq    $2, %rcx               # 4 doubles per vector
    testq   %rcx, %rcx
    jz      .Ldot_scalar_full
.Ldot_vec:
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $32, %r9
    addq    $32, %r10
    decq    %rcx
    jnz     .Ldot_vec
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r8,8)    # tmp[i] = sum
    # Handle remaining scalar elements
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Ldot_done_vec
.Ldot_scalar_tail:
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r9
    movq    %r13, %r10
    movq    %rbx, %rdx
    subq    %rcx, %rdx           # start index = n - remainder
    vxorpd  %xmm0, %xmm0, %xmm0
.Ldot_scalar:
    vmovsd  (%r9,%rdx,8), %xmm1
    vmulsd  (%r10,%rdx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .Ldot_scalar
    vmovsd  %xmm0, (%r15,%r8,8)    # tmp[i]
    jmp     .Ldot_done_vec
.Ldot_scalar_full:
    # No vector elements, all scalar
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r9
    movq    %r13, %r10
    xorl    %edx, %edx
    vxorpd  %xmm0, %xmm0, %xmm0
.Ldot_scalar_full_loop:
    vmovsd  (%r9,%rdx,8), %xmm1
    vmulsd  (%r10,%rdx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .Ldot_scalar_full_loop
    vmovsd  %xmm0, (%r15,%r8,8)    # tmp[i]
.Ldot_done_vec:

    # Now update y[j] += A[i][j] * tmp[i] for j = 0..n-1
    movq    %r8, %rax
    imulq   %rbx, %rax             # i*n
    leaq    (%r12,%rax,8), %r9     # A row
    vmovsd  (%r15,%r8,8), %xmm0    # tmp[i]
    vbroadcastsd %xmm0, %ymm0      # [tmp[i]]*4
    movq    %rbx, %rcx
    shrq    $2, %rcx               # vector count (4 doubles)
    testq   %rcx, %rcx
    jz      .Lupdate_scalar_full
    movq    %r14, %r11             # preserve y pointer
.Lupdate_vec:
    vmovupd (%r9), %ymm1           # A[i][j..j+3]
    vmovupd (%r11), %ymm2          # y[j..j+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r11)
    addq    $32, %r9
    addq    $32, %r11
    decq    %rcx
    jnz     .Lupdate_vec
    # Handle remaining scalar elements
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lrow_next
    movq    %rbx, %rdx
    subq    %rcx, %rdx           # start index = n - remainder
.Lupdate_scalar:
    vmovsd  (%r9,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%r11,%rdx,8)
    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .Lupdate_scalar
    jmp     .Lrow_next

.Lupdate_scalar_full:
    # No vector elements, all scalar
    movq    %r14, %r11
    xorl    %edx, %edx
.Lupdate_scalar_full_loop:
    vmovsd  (%r9,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%r11,%rdx,8)
    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .Lupdate_scalar_full_loop

.Lrow_next:
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
