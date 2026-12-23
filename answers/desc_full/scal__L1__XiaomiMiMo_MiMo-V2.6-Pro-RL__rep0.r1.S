# void scal(long n, double a, double *x);
#
# System V AMD64 ABI: integer and vector arguments use separate register
# sequences, assigned one register per argument:
#   arg1  long n    -> INTEGER class -> %rdi
#   arg2  double a  -> SSE    class  -> %xmm0
#   arg3  double *x -> INTEGER class -> %rsi   (2nd integer register!)
#
# Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
# AVX 256-bit path for 4 doubles at a time, scalar epilogue for the tail.

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              # n <= 0 -> nothing to do (n >= 1 by spec)
        jle     .Lexit

        vbroadcastsd %xmm0, %ymm1       # ymm1 = [a a a a]

        movq    %rsi, %rcx              # rcx = running pointer over x
        movq    %rdi, %rdx              # rdx = n
        andq    $3, %rdi                # rdi = n & 3   (scalar tail count)
        shrq    $2, %rdx                # rdx = n >> 2  (4-double vector blocks)

        testq   %rdx, %rdx
        je      .Ltail

        .p2align 4
.Lloop:
        vmovupd (%rcx), %ymm2           # load 4 doubles (unaligned-safe)
        vmulpd  %ymm1, %ymm2, %ymm2     # multiply by a
        vmovupd %ymm2, (%rcx)           # store back
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lloop

.Ltail:
        testq   %rdi, %rdi              # n % 4 elements left
        je      .Lexit

        .p2align 4
.Ltail_loop:
        vmovsd  (%rcx), %xmm2           # xmm1[0] == a
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        addq    $8, %rcx
        decq    %rdi
        jnz     .Ltail_loop

.Lexit:
        vzeroupper                      # clean upper halves of YMM registers
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
