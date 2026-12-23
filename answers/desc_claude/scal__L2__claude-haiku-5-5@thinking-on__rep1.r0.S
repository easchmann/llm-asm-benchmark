/* void scal(long n, double a, double *x)
 * x[i] = a * x[i] for i = 0 .. n-1
 *
 * Arguments (System V AMD64):
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 */

    .text
    .globl scal
    .type  scal, @function

scal:
    testq   %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}  (AVX2)

    movq    %rdi, %r8
    andq    $-8, %r8                # r8 = number of elements handled in 8-wide loop
    xorl    %ecx, %ecx              # rcx = index

.Lvec8:
    cmpq    %r8, %rcx
    jae     .Lrem
    vmovupd     (%rsi,%rcx,8), %ymm1
    vmovupd   32(%rsi,%rcx,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm1,     (%rsi,%rcx,8)
    vmovupd %ymm2,   32(%rsi,%rcx,8)
    addq    $8, %rcx
    jmp     .Lvec8

.Lrem:                              # scalar tail, 0..7 elements
    cmpq    %rdi, %rcx
    jae     .Lend
    vmovsd     (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1     # low lane of xmm0 is still a
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lrem

.Lend:
    vzeroupper                      # avoid AVX/SSE transition penalties on return

.Ldone:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
