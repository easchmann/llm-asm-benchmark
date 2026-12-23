    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
# Updates lower triangle (j <= i) of C: C = alpha * A * A^T + beta * C

syrk:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to safe (callee-saved) registers
    movq    %rdi, %r15          # n
    movq    %rsi, %r12          # m
    movq    %rdx, %r13          # C
    movq    %rcx, %r14          # A
    vmovapd %xmm0, %xmm15       # alpha
    vmovapd %xmm1, %xmm14       # beta

    # Outer loop over i = 0 .. n-1
    xorl    %ebx, %ebx          # i = 0
.L_i_loop:
    cmpq    %r15, %rbx          # if i >= n, exit
    jge     .L_done

    # Inner loop over j = 0 .. i
    xorl    %ecx, %ecx          # j = 0
.L_j_loop:
    cmpq    %rbx, %rcx          # if j > i, exit
    jg      .L_j_done

    # Compute row pointers
    # r10 = A + i*m
    movq    %r12, %rax
    imulq   %rbx, %rax
    leaq    (%r14,%rax,8), %r10

    # r11 = A + j*m
    movq    %r12, %rax
    imulq   %rcx, %rax
    leaq    (%r14,%rax,8), %r11

    # Dot product of row_i and row_j over m elements
    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0 (4 lanes)
    xorl    %edi, %edi            # k = 0

    # Vector loop: m / 4 iterations
    movq    %r12, %r9
    shrq    $2, %r9               # vector_count = m >> 2
    testq   %r9, %r9
    jz      .L_dot_after_vec

.L_dot_vec_loop:
    vmovupd (%r10,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdi
    decq    %r9
    jnz     .L_dot_vec_loop

.L_dot_after_vec:
    # Reduce 4 lanes in ymm0 to a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar remainder: m % 4
    movq    %r12, %r9
    andq    $3, %r9               # remainder = m & 3
    testq   %r9, %r9
    jz      .L_dot_done

.L_dot_scalar_loop:
    vmovsd  (%r10,%rdi,8), %xmm1
    vmovsd  (%r11,%rdi,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdi
    decq    %r9
    jnz     .L_dot_scalar_loop

.L_dot_done:
    # xmm0 now contains sum = dot(row_i, row_j)

    # Compute address of C[i][j]  (row-major: i*n + j)
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %rdx   # rdx = &C[i][j]

    # C[i][j] = alpha * sum + beta * C[i][j]
    vmovsd  %xmm0, %xmm1          # sum
    vmulsd  %xmm15, %xmm1, %xmm1  # alpha * sum
    vmovsd  (%rdx), %xmm2         # old C[i][j]
    vmulsd  %xmm14, %xmm2, %xmm2  # beta * old C[i][j]
    vaddsd  %xmm2, %xmm1, %xmm1   # result = alpha*sum + beta*old
    vmovsd  %xmm1, (%rdx)         # store back

    # Next j
    incq    %rcx
    jmp     .L_j_loop
.L_j_done:

    # Next i
    incq    %rbx
    jmp     .L_i_loop
.L_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
