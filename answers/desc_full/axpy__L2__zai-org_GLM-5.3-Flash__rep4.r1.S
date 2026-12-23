# void axpy(long n, double a, const double *x, double *y)
# Computes: y[i] = a * x[i] + y[i]
# Calling convention (System V AMD64): n -> rdi, a -> xmm0, x -> rsi, y -> rdx

    .text
    .globl axpy
    .type   axpy, @function

axpy:
    # Broadcast scalar a into both lanes of xmm1.
    # vmovddup (AVX) replicates the low double of the source into all lanes,
    # and is widely supported by the assembler (unlike the xmm->xmm form
    # of vbroadcastsd).
    vmovddup    %xmm0, %xmm1

    # Split n into a loop count of 4-element blocks and a scalar tail count
    movq    %rdi, %rax
    andq    $3, %rax            # rax = n % 4 (scalar remainder)
    shrq    $2, %rdi            # rdi = n / 4 (vector loop count)
    testq   %rdi, %rdi
    jz      .Ltail

    # --- Vector loop: process 4 doubles per iteration ---
.Lvec:
    vmovups (%rsi), %xmm2       # load x[i..i+1]   (unaligned load OK)
    vmovups 16(%rsi), %xmm3     # load x[i+2..i+3]
    vmulpd  %xmm1, %xmm2, %xmm2   # a * x[i..i+1]
    vmulpd  %xmm1, %xmm3, %xmm3   # a * x[i+2..i+3]
    vaddpd  (%rdx), %xmm2, %xmm2  # + y[i..i+1]
    vaddpd  16(%rdx), %xmm3, %xmm3 # + y[i+2..i+3]
    vmovups %xmm2, (%rdx)       # store y[i..i+1]  (unaligned store OK)
    vmovups %xmm3, 16(%rdx)     # store y[i+2..i+3]
    addq    $32, %rsi           # advance x by 4 doubles
    addq    $32, %rdx           # advance y by 4 doubles
    decq    %rdi
    jnz     .Lvec

    # --- Scalar tail: process remaining 0..3 elements ---
.Ltail:
    testq   %rax, %rax
    jz      .Ldone
.Ltail_loop:
    vmulsd  (%rsi), %xmm1, %xmm2  # a * x[i]
    vaddsd  (%rdx), %xmm2, %xmm2  # + y[i]
    vmovsd  %xmm2, (%rdx)         # store y[i]
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltail_loop

.Ldone:
    ret

    .size   axpy, . - axpy
    .section .note.GNU-stack, "", @progbits
