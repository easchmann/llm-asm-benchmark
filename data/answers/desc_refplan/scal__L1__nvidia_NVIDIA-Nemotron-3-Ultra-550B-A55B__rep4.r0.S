/* scal.s - AVX2 implementation of scal(n, a, x) */
#include <sys/asm.h>

.text
.p2align 4
.globl scal
.type scal, @function
scal:
        /* rdi = n, rsi = x, xmm0 = a */
        mov     %rdi, %rax            # rax = n
        and     $-4, %rax             # rax = n & -4 (end of vector part)
        vbroadcastsd %xmm0, %ymm0     # ymm0 = [a,a,a,a]

        xor     %rcx, %rcx            # rcx = element index i

        /* ---- vector loop: 4 doubles per iteration ---- */
        .p2align 4
.Lvec_loop:
        cmp     %rax, %rcx
        jge     .Lscalar_loop

        vmovupd (%rsi,%rcx,8), %ymm1          # load x[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1           # multiply by a
        vmovupd %ymm1, (%rsi,%rcx,8)          # store back

        add     $4, %rcx
        jmp     .Lvec_loop

        /* ---- scalar tail: 1 double per iteration ---- */
        .p2align 4
.Lscalar_loop:
        cmp     %rdi, %rcx
        jge     .Ldone

        vmovsd  (%rsi,%rcx,8), %xmm1          # load x[i]
        vmulsd  %xmm0, %xmm1, %xmm1           # multiply by a
        vmovsd  %xmm1, (%rsi,%rcx,8)          # store back

        inc     %rcx
        jmp     .Lscalar_loop

.Ldone:
        vzeroupper
        ret
.size scal, .-scal
