    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V calling convention:
    # %rdi = n
    # %rsi = m
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = C
    # %rcx = A

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store constants in callee-saved registers
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = m
    movq    %rdx, %r14    # r14 = C base
    movq    %rcx, %r15    # r15 = A base

    # alpha in %xmm0, beta in %xmm1

    # Outer loop: i from 0 to n-1
    xorq    %rdi, %rdi    # i = 0

.Louter:
    movq    %rdi, %rbx    # rbx = i (64-bit)

    # Step 1: C[i][j] *= beta for j = 0..i
    # &C[i][0] = r14 + i * n * 8
    imulq   %r12, %rbx, %rax   # rax = i * n
    shlq    $3, %rax           # rax = i * n * 8
    addq    %r14, %rax         # rax = &C[i][0]

    xorq    %rdx, %rdx         # j = 0
.Lbeta_loop:
    cmpq    %rbx, %rdx
    jg      .Lbeta_done
    vmulsd  %xmm1, (%rax,%rdx,8), %xmm2
    vmovsd  %xmm2, (%rax,%rdx,8)
    incq    %rdx
    jmp     .Lbeta_loop
.Lbeta_done:

    # Step 2: For j = 0..i, accumulate dot product
    xorq    %rsi, %rsi         # j = 0
.Lj_loop:
    cmpq    %rbx, %rsi
    jg      .Lnext_i

    # Compute dot = sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
    # &A[i][0] = r15 + i * m * 8
    # &A[j][0] = r15 + j * m * 8
    imulq   %r13, %rbx, %r8    # r8 = i * m
    shlq    $3, %r8            # r8 = i * m * 8
    addq    %r15, %r8          # r8 = &A[i][0]

    imulq   %r13, %rsi, %r9    # r9 = j * m
    shlq    $3, %r9            # r9 = j * m * 8
    addq    %r15, %r9          # r9 = &A[j][0]

    xorq    %rdx, %rdx         # k = 0
    xorpd   %xmm3, %xmm3       # dot = 0.0
.Lk_loop:
    cmpq    %r13, %rdx
    jge     .Lk_done
    vmovsd  (%r8,%rdx,8), %xmm4
    vmulsd  (%r9,%rdx,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    # C[i*n+j] += alpha * dot
    # &C[i][j] = r14 + i*n*8 + j*8
    # We already have &C[i][0] in rax from before (but rax may have been modified)
    # Recompute or save it. Let me recompute.
    imulq   %r12, %rbx, %rax   # rax = i * n
    shlq    $3, %rax           # rax = i * n * 8
    addq    %r14, %rax         # rax = &C[i][0]

    vmulsd  %xmm0, %xmm3, %xmm5   # alpha * dot
    vmovsd  (%rax,%rsi,8), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax,%rsi,8)

    incq    %rsi
    jmp     .Lj_loop

.Lnext_i:
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
