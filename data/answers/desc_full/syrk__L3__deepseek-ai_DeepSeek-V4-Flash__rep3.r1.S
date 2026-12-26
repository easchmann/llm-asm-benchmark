    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              # align stack

    # Move parameters to callee-saved registers
    movq    %rdi, %r12            # n
    movq    %rsi, %r13            # m
    movq    %rdx, %r14            # C
    movq    %rcx, %r15            # A
    movsd   %xmm0, %xmm8          # alpha
    movsd   %xmm1, %xmm9          # beta

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm8, %ymm14    # ymm14 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm9, %ymm15    # ymm15 = [beta, beta, beta, beta]

    # Loop over i (rows of C) from 0 to n-1
    xorq    %r10, %r10            # i = 0
.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Lend

    # Compute address of row i in C: C + i*n
    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %r8  # r8 = &C[i][0]

    # Loop over j (columns) from 0 to i (lower triangle)
    xorq    %r11, %r11            # j = 0
.Lcol_loop:
    cmpq    %r10, %r11
    jg      .Lnext_row

    # Compute address of C[i][j] = C + i*n + j
    leaq    (%r8, %r11, 8), %rbx  # rbx = &C[i][j]

    # Compute addresses for A[i] and A[j]
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r9  # r9 = &A[i][0]
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %rcx # rcx = &A[j][0]

    # Initialize accumulator to 0
    vxorpd  %ymm13, %ymm13, %ymm13   # sum = 0 (4 doubles)
    xorq    %rdx, %rdx               # k = 0

    # Vectorized dot product with 4-element chunks
.Ldot_loop:
    # Check if we can do a vector chunk (need at least 4 elements remaining)
    movq    %r13, %rax
    subq    %rdx, %rax              # rax = m - k
    cmpq    $4, %rax
    jl      .Lscalar_remainder

    # Vector chunk: process 4 elements
    vmovupd (%r9, %rdx, 8), %ymm10       # load 4 from A[i]
    vmovupd (%rcx, %rdx, 8), %ymm11      # load 4 from A[j]
    vmulpd  %ymm11, %ymm10, %ymm10       # multiply
    vaddpd  %ymm10, %ymm13, %ymm13       # accumulate
    addq    $4, %rdx
    jmp     .Ldot_loop

.Lscalar_remainder:
    cmpq    %r13, %rdx
    jge     .Ldot_done
    movsd   (%r9, %rdx, 8), %xmm10
    movsd   (%rcx, %rdx, 8), %xmm11
    mulsd   %xmm11, %xmm10
    vaddsd  %xmm10, %xmm13, %xmm13
    incq    %rdx
    jmp     .Lscalar_remainder

.Ldot_done:
    # Horizontal sum of ymm13 (4 doubles)
    vextractf128 $1, %ymm13, %xmm10   # xmm10 = upper 2 doubles
    vaddpd  %xmm10, %xmm13, %xmm13    # xmm13 = lower + upper
    vhaddpd %xmm13, %xmm13, %xmm13    # sum of 2 doubles
    vmovsd  %xmm13, %xmm13, %xmm12    # xmm12 = dot product sum

    # Compute C[i][j] = alpha * sum + beta * C[i][j]
    mulsd   %xmm8, %xmm12             # alpha * sum
    movsd   (%rbx), %xmm10            # load C[i][j]
    mulsd   %xmm9, %xmm10             # beta * C[i][j]
    addsd   %xmm10, %xmm12            # alpha*sum + beta*C[i][j]
    movsd   %xmm12, (%rbx)            # store back to C[i][j]

    incq    %r11
    jmp     .Lcol_loop

.Lnext_row:
    incq    %r10
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size syrk, .-syrk
