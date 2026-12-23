# scal.S — void scal(long n, double a, double *x): x[i] = a*x[i], in place.
# x86-64 Linux, System V ABI, GNU as, AT&T syntax. Uses AVX, no AVX-512.
#
# Previous bug (fixed here): the scalar tail loop did vmulsd into %xmm0,
# destroying the scalar `a` after the first tail element, so every
# subsequent tail element was multiplied by the previous product instead.
# The tail now loads each element into a scratch register and keeps `a`
# intact in %xmm0.

        .text
        .globl  scal
        .type   scal, @function
scal:
        vbroadcastsd    %xmm0, %ymm0        # ymm0 = {a,a,a,a}; low lane = a

        movq    %rdi, %rax
        andq    $-4, %rax                   # rax = n & ~3: count handled by SIMD loop

        leaq    (%rsi,%rax,8), %rdx         # rdx = x + 8*rax: start of scalar tail
        subq    %rax, %rdi                  # rdi = n - rax: tail element count (0..3)

        testq   %rax, %rax
        je      .Ltail                      # n < 4: SIMD loop skipped entirely

.Lvec_loop:
        vmovupd (%rsi), %ymm1               # 4 doubles (may be unaligned)
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        cmpq    %rdx, %rsi
        jne     .Lvec_loop

.Ltail:
        testq   %rdi, %rdi
        je      .Ldone                      # n multiple of 4: no tail
.Ltail_loop:
        vmovsd  (%rdx), %xmm1               # scratch: x[i]
        vmulsd  %xmm0, %xmm1, %xmm1         # xmm1 = a * x[i]; a preserved in xmm0
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

# Build: gcc -mavx -c scal.S -o scal.o
