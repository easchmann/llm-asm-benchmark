    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64 ABI:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = C
#   r9  = A

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save alpha and beta in memory or in registers we won't clobber
    # Let's save alpha in rbx... no, rbx is saved already.
    # We'll keep alpha in xmm14 and beta in xmm15
    vmovsd  %xmm0, -8(%rsp)   # save alpha
    vmovsd  %xmm1, -16(%rsp)  # save beta

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    movq    %r8, %r14       # r14 = C
    movq    %r9, %r15       # r15 = A

    # Outer loop: i from 0 to n-1
    xorq    %r10, %r10      # i = 0

.Louter:
    # r10 = i
    # Inner loop: j from 0 to i
    xorq    %r11, %r11      # j = 0

.Linner:
    # Compute dot = sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
    # &A[i*m] = r15 + i*m*8
    # &A[j*m] = r15 + j*m*8

    movq    %r10, %rax
    imulq   %r13, %rax      # rax = i*m
    movq    %r11, %rcx
    imulq   %r13, %rcx      # rcx = j*m

    leaq    (%r15, %rax, 8), %rax  # rax = &A[i*m]
    leaq    (%r15, %rcx, 8), %rcx  # rcx = &A[j*m]

    # Accumulate dot product using AVX
    vpxor   %ymm0, %ymm0
    vpxor   %ymm1, %ymm1
    vpxor   %ymm2, %ymm2
    vpxor   %ymm3, %ymm3

    movq    %r13, %rdx      # d = m

.Ldot:
    cmpq    $4, %rdx
    jl      .Ldot_tail

    vmovupd (%rax), %ymm4
    vmovupd (%rcx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0

    vmovupd 32(%rax), %ymm4
    vmovupd 32(%rcx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm1

    vmovupd 64(%rax), %ymm4
    vmovupd 64(%rcx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm2

    vmovupd 96(%rax), %ymm4
    vmovupd 96(%rcx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm3

    addq    $128, %rax
    addq    $128, %rcx
    subq    $16, %rdx

    jmp     .Ldot

.Ldot_tail:
    # Handle remaining 0-3 elements
    testq   %rdx, %rdx
    je      .Ldot_done

    # Process one element at a time for the tail
    vmovsd  (%rax), %xmm4
    vmovsd  (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0

    decq    %rdx
    je      .Ldot_done
    addq    $8, %rax
    addq    $8, %rcx

    vmovsd  (%rax), %xmm4
    vmovsd  (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0

    decq    %rdx
    je      .Ldot_done
    addq    $8, %rax
    addq    $8, %rcx

    vmovsd  (%rax), %xmm4
    vmovsd  (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0

.Ldot_done:
    # Reduce ymm1, ymm2, ymm3 into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0
    # ymm0 = [a, b, c, d]
    vmovlopd %ymm0, %xmm0      # [a, b]
    vpermilpd $0x20, %ymm0, %ymm1
    vmovlopd  %ymm1, %xmm1     # [c, d]
    vaddpd    %xmm1, %xmm0     # [a+c, b+d]

    # Horizontal sum of xmm0
    vextractf128 $0, %ymm0, %ymm1  # This is problematic since ymm0 was used
    # Let me use a different approach
    # After vaddpd %xmm1, %xmm0, xmm0 = [s0, s1]
    # We want s0 + s1

    # Extract the second element by permuting
    vpermilpd $0x01, %xmm0, %xmm1   # xmm1 = [s1, s1]
    vaddsd    %xmm1, %xmm0          # xmm0 = s0 + s1

    # Now xmm0 = dot product
    # Load C[i*n + j]
    movq    %r10, %rax
    imulq   %r12, %rax      # rax = i*n
    addq    %r11, %rax      # rax = i*n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &C[i*n+j]

    vmovsd  (%rax), %xmm1   # xmm1 = C[i*n+j]

    # Multiply by beta
    vmovsd  -16(%rsp), %xmm2  # xmm2 = beta
    vmulsd  %xmm2, %xmm1, %xmm1  # xmm1 = beta * C[i*n+j]

    # Add alpha * dot
    vmovsd  -8(%rsp), %xmm2  # xmm2 = alpha
    vmulsd  %xmm0, %xmm2, %xmm2  # xmm2 = alpha * dot
    vaddsd  %xmm2, %xmm1, %xmm1  # xmm1 = beta*C + alpha*dot

    # Store back
    vmovsd  %xmm1, (%rax)

    # Increment j
    incq    %r11
    cmpq    %r10, %r11
    jle     .Linner

    # Increment i
    incq    %r10
    cmpq    %r12, %r10
    jl      .Louter

.Lend:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroall
    ret

    .size syrk, .-syrk
