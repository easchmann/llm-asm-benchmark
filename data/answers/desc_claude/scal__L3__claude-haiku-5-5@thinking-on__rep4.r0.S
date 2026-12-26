    .text
    .globl scal
    .type scal, @function

# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x
scal:
    testq   %rdi, %rdi
    jle     .Ldone                  # nothing to do if n <= 0

    unpcklpd %xmm0, %xmm0           # xmm0 = [a, a]

    # Main loop: 8 doubles per iteration
    movq    %rdi, %rax
    shrq    $3, %rax
    jz      .Lrem
.Lloop8:
    movupd  (%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    movupd  32(%rsi), %xmm3
    movupd  48(%rsi), %xmm4
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4
    movupd  %xmm1, (%rsi)
    movupd  %xmm2, 16(%rsi)
    movupd  %xmm3, 32(%rsi)
    movupd  %xmm4, 48(%rsi)
    addq    $64, %rsi
    decq    %rax
    jnz     .Lloop8

    # Remainder r = n & 7 (kept in rdx)
.Lrem:
    movq    %rdi, %rdx
    andq    $7, %rdx

    cmpq    $4, %rdx
    jb      .Lrem2
    movupd  (%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    movupd  %xmm1, (%rsi)
    movupd  %xmm2, 16(%rsi)
    addq    $32, %rsi
    subq    $4, %rdx

.Lrem2:
    cmpq    $2, %rdx
    jb      .Lrem1
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi)
    addq    $16, %rsi
    subq    $2, %rdx

.Lrem1:
    testq   %rdx, %rdx
    jz      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

.Ldone:
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
