    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r14          # r14 = C
    movq    %rcx, %r15          # r15 = A

    # Broadcast alpha and beta to ymm8, ymm9
    vbroadcastsd %xmm0, %ymm8   # ymm8 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm9   # ymm9 = [beta, beta, beta, beta]

    # Outer loop over i = 0 to n-1
    xorq    %rbx, %rbx          # rbx = i = 0
.Louter:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Inner loop over j = 0 to i
    xorq    %r8, %r8            # r8 = j = 0
.Linner:
    cmpq    %rbx, %r8
    jg      .Lnext_i

    # Compute address of C[i][j] -> rdx
    # element index = i*n + j
    movq    %rbx, %rax          # rax = i
    imulq   %r12, %rax          # rax = i*n
    addq    %r8, %rax           # rax = i*n + j
    leaq    (%r14,%rax,8), %rdx # rdx = &C[i][j]

    # Compute base addresses for A[i] and A[j]
    # A[i] base = A + i*m*8
    movq    %rbx, %r9           # r9 = i
    imulq   %r13, %r9           # r9 = i*m
    leaq    (%r15,%r9,8), %r10  # r10 = &A[i][0]
    # A[j] base = A + j*m*8
    movq    %r8, %r9            # r9 = j
    imulq   %r13, %r9           # r9 = j*m
    leaq    (%r15,%r9,8), %r11  # r11 = &A[j][0]

    # Initialize accumulator ymm12 to zero
    vxorps  %ymm12, %ymm12, %ymm12

    # k-loop over 0..m-1, vectorized by 4
    xorq    %rax, %rax          # rax = k = 0
    movq    %r13, %rcx          # rcx = m
    andq    $-4, %rcx           # rcx = m & ~3
.Lk_loop:
    cmpq    %rcx, %rax
    jge     .Lk_remainder

    # Load 4 doubles from A[i][k]
    vmovupd (%r10,%rax,8), %ymm10
    # Load 4 doubles from A[j][k]
    vmovupd (%r11,%rax,8), %ymm11
    # Multiply and accumulate
    vmulpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm12, %ymm12

    addq    $4, %rax
    jmp     .Lk_loop

.Lk_remainder:
    # Residual k from m & ~3 to m-1, scalar
    movq    %r13, %rcx
    andq    $3, %rcx            # number of remaining elements
    cmpq    $0, %rcx
    je      .Lsum_done

    movq    %r13, %rdi
    subq    %rcx, %rdi          # rdi = k_start = m - (m%4)
    movq    %rdi, %rax

.Lscalar_k:
    cmpq    %r13, %rax
    jge     .Lsum_done
    # Load A[i][k] and A[j][k]
    movsd   (%r10,%rax,8), %xmm0
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm1, %xmm0
    vaddsd  %xmm0, %xmm12, %xmm12
    addq    $1, %rax
    jmp     .Lscalar_k

.Lsum_done:
    # Horizontal sum of ymm12 into xmm12 (scalar)
    vextractf128 $1, %ymm12, %xmm13
    vaddpd  %xmm13, %xmm12, %xmm12
    vpermilpd $1, %xmm12, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12   # xmm12 = sum

    # Compute: sum = alpha * sum + beta * C[i][j]
    vmulsd  %xmm8, %xmm12, %xmm12    # sum * alpha
    movsd   (%rdx), %xmm13           # load C[i][j]
    vmulsd  %xmm9, %xmm13, %xmm13    # beta * C[i][j]
    vaddsd  %xmm13, %xmm12, %xmm12   # alpha*sum + beta*C[i][j]
    movsd   %xmm12, (%rdx)           # store back

    # Increment j and continue inner loop
    addq    $1, %r8
    jmp     .Linner

.Lnext_i:
    addq    $1, %rbx
    jmp     .Louter

.Ldone:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
