# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#
# Strategy:
#   - Broadcast the scalar a into a ymm register once.
#   - Main loop: process 4 doubles per iteration with AVX (vmulpd, ymm).
#   - Tail: 1 pair (2 doubles) via xmm, then at most 1 scalar via vmulsd.
#
# Assemble with: as scal.S -o scal.o  (GNU as, AT&T syntax)

    .text
    .globl scal
    .type  scal, @function

scal:
    # Broadcast a into all lanes of ymm1 (also usable as xmm1 for pairs).
    vbroadcastsd    %xmm0, %ymm1

    movq    %rdi, %rax          # rax = remaining element count
    movq    %rsi, %r9           # r9 = current pointer into x

    # ------------------------------------------------------------
    # Main loop: 4 doubles (32 bytes) per iteration using AVX.
    # ------------------------------------------------------------
.Lloop4:
    cmpq    $4, %rax
    jb      .Ltail2
    vmovupd (%r9), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9)
    addq    $32, %r9
    subq    $4, %rax
    jmp     .Lloop4

    # ------------------------------------------------------------
    # Tail: exactly 2 doubles remaining -> one xmm multiply.
    # ------------------------------------------------------------
.Ltail2:
    cmpq    $2, %rax
    jb      .Ltail1
    vmovupd (%r9), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r9)
    addq    $16, %r9
    subq    $2, %rax

    # ------------------------------------------------------------
    # Tail: exactly 1 double remaining -> scalar multiply.
    # ------------------------------------------------------------
.Ltail1:
    testq   %rax, %rax
    jz      .Ldone
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

.Ldone:
    vzeroupper                  # clear upper ymm bits (AVX/SSE transition safety)
    ret

    .size scal, .-scal
