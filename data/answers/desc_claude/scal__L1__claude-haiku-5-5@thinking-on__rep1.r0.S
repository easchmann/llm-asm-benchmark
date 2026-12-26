/* void scal(long n, double a, double *x)
 *   for i in [0, n): x[i] <- a * x[i]
 *
 * Arguments (System V AMD64):
 *   rdi = n, xmm0 = a, rsi = x
 *
 * Uses AVX/AVX2 only. Processes 4 doubles per iteration with ymm
 * registers, then handles the remaining 0-3 elements with scalar
 * AVX instructions. Calls no other functions.
 */

    .text
    .globl scal
    .type  scal, @function
scal:
    testq   %rdi, %rdi              # n <= 0: nothing to do
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}

    xorq    %rax, %rax              # i = 0
    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n / 4 (number of vector blocks)
    testq   %rcx, %rcx
    jz      .Ltail_setup

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1    # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # multiply by a
    vmovupd %ymm1, (%rsi,%rax,8)    # store back
    addq    $4, %rax
    decq    %rcx
    jnz     .Lloop4

.Ltail_setup:
    movq    %rdi, %rcx
    subq    %rax, %rcx              # rcx = n - i (0..3 remaining)
    jle     .Lend

.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1     # low lane of xmm0 still holds a
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Ltail

.Lend:
    vzeroupper                      # avoid AVX/SSE transition penalties
.Ldone:
    ret
    .size  scal, .-scal

    .section .note.GNU-stack,"",@progbits
