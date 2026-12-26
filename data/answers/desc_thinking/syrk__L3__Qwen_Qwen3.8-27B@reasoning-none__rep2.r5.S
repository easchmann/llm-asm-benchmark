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
    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save alpha and beta on stack (use rsp-relative addressing)
    # After pushes, rsp is at base. We'll use -8(%rsp) and -16(%rsp)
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
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    movq    %r13, %rdx      # d = m

.Ldot:
    cmpq    $16, %rdx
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
    # Handle remaining 0-15 elements. Process in chunks of 4 for efficiency.
    cmpq    $4, %rdx
    jl      .Ldot_tail_small

    # Process 4 doubles at a time using SSE
.Ldot_tail4:
    vmovupd (%rax), %xmm4
    vmovupd (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %ymm0, %ymm0

    addq    $32, %rax
    addq    $32, %rcx
    subq    $4, %rdx

    cmpq    $4, %rdx
    jge     .Ldot_tail4

.Ldot_tail_small:
    # Handle 0-3 remaining elements
    testq   %rdx, %rdx
    je      .Ldot_done

    # Process one element
    vmovsd  (%rax), %xmm4
    vmovsd  (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %ymm0, %ymm0
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    je      .Ldot_done

    vmovsd  (%rax), %xmm4
    vmovsd  (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %ymm0, %ymm0
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    je      .Ldot_done

    vmovsd  (%rax), %xmm4
    vmovsd  (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %ymm0, %ymm0

.Ldot_done:
    # Reduce ymm1, ymm2, ymm3 into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    # First combine upper half with lower half
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = upper 128 bits [c, d]
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]

    # Now combine the two elements in xmm0
    vshufpd $0x1, %xmm0, %xmm0, %xmm1  # xmm1 = [b+d, b+d]
    vaddpd  %xmm1, %xmm0, %xmm0         # xmm0 = [(a+c)+(b+d), (a+c)+(b+d)]

    # Now xmm0 = dot product (in both 64-bit lanes)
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
    jbe     .Linner

    # Increment i
    incq    %r10
    cmpq    %r12, %r10
    jb      .Louter

.Lend:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
