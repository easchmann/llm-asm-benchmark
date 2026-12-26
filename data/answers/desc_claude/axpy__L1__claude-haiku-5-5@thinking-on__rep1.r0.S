/* void axpy(long n, double a, const double *x, double *y)
 *
 * y[i] = a * x[i] + y[i] for i in [0, n)
 *
 * Arguments (System V AMD64):
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * The multiply and add are separate (no FMA), so each element is rounded
 * the same way as the scalar expression a*x[i] + y[i].
 */

        .text
        .globl  axpy
        .type   axpy, @function

axpy:
        xorl    %ecx, %ecx              # i = 0
        vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}
        movq    %rdi, %r8
        andq    $-4, %r8                # r8 = n rounded down to a multiple of 4

.Lvec_loop:
        cmpq    %r8, %rcx
        jae     .Ltail
        vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
        vmovupd (%rdx,%rcx,8), %ymm2    # y[i..i+3]
        vaddpd  %ymm2, %ymm1, %ymm1     # a*x + y
        vmovupd %ymm1, (%rdx,%rcx,8)    # store back to y
        addq    $4, %rcx
        jmp     .Lvec_loop

.Ltail:
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1    # x[i]
        vmulsd  %xmm0, %xmm1, %xmm1     # a * x[i] (low lane of ymm0 is a)
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # + y[i]
        vmovsd  %xmm1, (%rdx,%rcx,8)    # y[i] = result
        incq    %rcx
        jmp     .Ltail

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
