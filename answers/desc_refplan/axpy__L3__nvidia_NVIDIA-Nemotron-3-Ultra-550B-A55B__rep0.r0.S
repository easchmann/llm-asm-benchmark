/* axpy.S - AVX2 implementation of y += a*x */
#include <linux/unistd.h>

.text
.globl axpy
.type axpy, @function
axpy:
        /* Arguments:
         *   rdi = n (long)
         *   rsi = x (const double *)
         *   rdx = y (double *)
         *   xmm0 = a (double)
         */
        vbroadcastsd  %xmm0, %ymm0          # broadcast a to all 4 lanes of ymm0
        mov     %rdi, %rax                  # rax = n
        and     $-4, %rax                   # rax = n & -4 (largest multiple of 4 <= n)
        xor     %rcx, %rcx                  # rcx = element index i = 0

.Lvec_loop:
        cmp     %rax, %rcx
        jge     .Lvec_done

        vmovupd (%rsi,%rcx,8), %ymm1        # load 4 doubles from x[i]
        vmulpd  %ymm0, %ymm1, %ymm1         # ymm1 = a * x[i..i+3]
        vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
        vmovupd %ymm1, (%rdx,%rcx,8)        # store back to y[i..i+3]

        add     $4, %rcx
        jmp     .Lvec_loop

.Lvec_done:
        cmp     %rdi, %rcx
        jge     .Ldone

.Lscalar_loop:
        vmovsd  (%rsi,%rcx,8), %xmm1        # load x[i]
        vmulsd  %xmm0, %xmm1, %xmm1         # xmm1 = a * x[i]
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
        vmovsd  %xmm1, (%rdx,%rcx,8)        # store y[i]

        inc     %rcx
        cmp     %rdi, %rcx
        jl      .Lscalar_loop

.Ldone:
        vzeroupper
        ret
.size axpy, .-axpy
