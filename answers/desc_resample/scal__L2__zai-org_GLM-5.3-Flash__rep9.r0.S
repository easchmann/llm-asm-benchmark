# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n in %rdi, a in %xmm0, x in %rsi
#
# Strategy:
#   - broadcast scalar a into a YMM register
#   - process 4 doubles per iteration with AVX (unaligned ops handle any x)
#   - handle remaining 0..3 elements with scalar SSE ops
    .text
    .globl scal
    .type  scal, @function
scal:
    # %ymm0 = broadcast(a)
    vbroadcastsd %xmm0, %ymm0

    # %rax = n & ~3   -> number of elements processed by the vector loop
    movq  %rdi, %rax
    andq  $-4, %rax

    # %rcx = n - (n & ~3) -> remainder count in [0, 3]
    movq  %rdi, %rcx
    subq  %rax, %rcx

    # %rdx = x + (n & ~3) -> base pointer of the scalar tail
    leaq  (%rsi,%rax,8), %rdx

    # ---- vector loop: 4 doubles at a time ----
    xorl  %r8d, %r8d
.Lvec_loop:
    cmpq  %rax, %r8
    jae   .Ltail
    vmulpd  (%rsi,%r8,8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi,%r8,8)
    addq  $4, %r8
    jmp   .Lvec_loop

    # ---- scalar tail: 0..3 doubles ----
.Ltail:
    testq %rcx, %rcx
    je    .Ldone
.Ltail_loop:
    vmulsd  (%rdx), %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq  $8, %rdx
    decq  %rcx
    jne   .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    # Mark stack as non-executable (not required, but good hygiene)
    .section .note.GNU-stack,"",@progbits
