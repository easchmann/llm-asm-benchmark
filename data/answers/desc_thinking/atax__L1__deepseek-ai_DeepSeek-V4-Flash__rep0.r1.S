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
    # Vectorized zeroing
    mov     %rbx, %r8
    shrq    $3, %r8         # number of 4-double groups (32 bytes)
    shlq    $5, %r8
    xorl    %eax, %eax
.Lzero_y_loop:
    vpxor   %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax)
    addq    $32, %rax
    cmpq    %r8, %rax
    jl      .Lzero_y_loop
    # Handle remaining elements (< 4 doubles)
    movq    %rbx, %r8
    andq    $3, %r8
    xorl    %eax, %eax
.Lzero_y_rem:
    cmpq    %r8, %rax
    jge     .Lzero_y_done
    movl    $0, (%r14,%rax,8)
    incq    %rax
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
    leaq    (%r12,%rax,8), %r9     # pointer to row start
    movq    %r13, %r10             # x pointer
    movq    %rbx, %rcx             # n
    shrq    $3, %rcx               # 4 doubles per vector
    testq   %rcx, %rcx
    jz      .Ldot_scalar
.Ldot_vec:
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $32, %r9
    addq    $32, %r10
    decq    %rcx
    jnz     .Ldot_vec
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm1
    vmovsd  %xmm1, %xmm0, %xmm0    # keep just scalar
    vmovsd  %xmm0, (%r15,%r8,8)    # tmp[i] = sum
    # Handle remaining scalar elements
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Ldot_done_vec
.Ldot_scalar:
    # scalar tail
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r9
    movq    %r13, %r10
    movq    %rbx, %rcx
    andq    $3, %rcx
    xorl    %edx, %edx
    vmovsd  (%r9,%rdx,8), %xmm1
    vmulsd  (%r10,%rdx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    cmpq    %rcx, %rdx
    jl      .Ldot_scalar
    vmovsd  %xmm0, (%r15,%r8,8)    # tmp[i]
.Ldot_done_vec:

    # Now update y[j] += A[i][j] * tmp[i] for j = 0..n-1
    movq    %r8, %rax
    imulq   %rbx, %rax             # i*n
    leaq    (%r12,%rax,8), %r9     # A row
    vmovsd  (%r15,%r8,8), %xmm0    # tmp[i]
    vbroadcastsd %xmm0, %ymm0      # [tmp[i]]*4
    movq    %rbx, %rcx
    shrq    $3, %rcx               # vector count
    testq   %rcx, %rcx
    jz      .Lupdate_scalar_vec
.Lupdate_vec:
    vmovupd (%r9), %ymm1           # A[i][j..j+3]
    vmovupd (%r14), %ymm2          # y[j..j+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r14)
    addq    $32, %r9
    addq    $32, %r14
    decq    %rcx
    jnz     .Lupdate_vec
    # scalar tail
.Lupdate_scalar_vec:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lrow_next
.Lupdate_scalar:
    vmovsd  (%r9), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%r14), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%r14)
    addq    $8, %r9
    addq    $8, %r14
    decq    %rcx
    jnz     .Lupdate_scalar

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
