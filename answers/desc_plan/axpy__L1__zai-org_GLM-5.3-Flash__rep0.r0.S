# void axpy(long n, double a, const double *x, double *y)
#   y[i] = a * x[i] + y[i]  for i in [0, n)
#
# System V AMD64 ABI, GNU assembler, AT&T syntax.
# Requires AVX (256-bit FP). No AVX-512, no function calls.
#
# Register usage:
#   RDI = remaining element count (decremented)
#   RSI = walking pointer into x
#   RDX = walking pointer into y
#   XMM0/YMM0 = scratch (loads/computes/stores)
#   YMM1 = a broadcast to all 4 lanes

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # broadcast a into all lanes of YMM1
        vbroadcastsd    %xmm0, %ymm1

        # main vector loop: 4 doubles per iteration while n >= 4
.Lloop4:
        cmp     $4, %rdi
        jl      .Ltail
        vmovupd (%rsi), %ymm0          # x[i..i+3]
        vmulpd  %ymm1, %ymm0, %ymm0    # a * x[i..i+3]
        vaddpd  (%rdx), %ymm0, %ymm0   # + y[i..i+3]
        vmovupd %ymm0, (%rdx)          # y[i..i+3] = result
        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi
        j       .Lloop4

        # scalar tail: remaining n % 4 doubles (0..3)
.Ltail:
        test    %rdi, %rdi
        je      .Ldone
.Lscalar:
        vmovsd  (%rsi), %xmm0          # x[i]
        vmulsd  %xmm1, %xmm0, %xmm0    # a * x[i]  (low lane of ymm1 == a)
        vaddsd  (%rdx), %xmm0, %xmm0   # + y[i]
        vmovsd  %xmm0, (%rdx)          # y[i] = result
        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
