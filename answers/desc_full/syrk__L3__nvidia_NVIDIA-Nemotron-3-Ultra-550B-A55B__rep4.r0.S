# SYRK implementation: C := alpha * A * A^T + beta * C (lower triangle only)
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# x86-64, GNU assembler, AT&T syntax, System V ABI, AVX2

.text
.globl syrk
.type syrk, @function
syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # m
    movq    %r8,  %r13        # C (base)
    movq    %r9,  %r14        # A (base)
    vmovsd  %xmm0, %xmm2      # alpha
    vmovsd  %xmm1, %xmm3      # beta

    xorq    %r15, %r15        # i = 0
.loop_i:
    cmpq    %r15, %rbx
    jge     .end_i

    # base_A_i = A + i * m * 8
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r11   # %r11 = base_A_i

    # base_C_i = C + i * n * 8
    movq    %r15, %rax
    imulq   %rbx, %rax
    leaq    (%r13,%rax,8), %r10   # %r10 = base_C_i

    xorq    %r8, %r8        # j = 0
.loop_j:
    cmpq    %r8, %r15
    jg      .end_j

    # base_A_j = A + j * m * 8
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rcx   # %rcx = base_A_j

    # Dot product of rows %r11 and %rcx (length %r12)
    vxorpd  %ymm4, %ymm4, %ymm4   # vector accumulator
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar remainder accumulator

    # Vectorized part (4 doubles per iteration)
    movq    %r12, %rdx
    shrq    $2, %rdx              # %rdx = m / 4
    xorq    %r9, %r9              # k = 0
    testq   %rdx, %rdx
    jz      .scalar_loop

.vector_loop:
    vmovupd (%r11,%r9,8), %ymm0   # load A[i][k..k+3]
    vmovupd (%rcx,%r9,8), %ymm1   # load A[j][k..k+3]
    vmulpd  %ymm1, %ymm0, %ymm2   # multiply
    vaddpd  %ymm2, %ymm4, %ymm4   # accumulate
    addq    $4, %r9
    decq    %rdx
    jnz     .vector_loop

.scalar_loop:
    cmpq    %r9, %r12
    jge     .dot_done
.scalar_iter:
    vmovsd  (%r11,%r9,8), %xmm0
    vmovsd  (%rcx,%r9,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %r9
    cmpq    %r9, %r12
    jl      .scalar_iter

.dot_done:
    # Horizontal sum of %ymm4 (4 partial sums)
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4   # add high 2 to low 2
    vhaddpd %xmm4, %xmm4, %xmm4   # sum the two pairs -> total in %xmm4[0]
    vaddsd  %xmm5, %xmm4, %xmm4   # add scalar remainder

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r10,%r8,8), %xmm0   # load C[i][j]
    vmulsd  %xmm3, %xmm0, %xmm0   # beta * C[i][j]
    vmulsd  %xmm2, %xmm4, %xmm4   # alpha * dot
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r8,8)   # store back

    incq    %r8
    jmp     .loop_j

.end_j:
    incq    %r15
    jmp     .loop_i

.end_i:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
