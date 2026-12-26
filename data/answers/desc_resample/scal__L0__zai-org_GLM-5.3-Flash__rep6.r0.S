# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)

    .text
    .globl  scal
    .type   scal, @function

# System V AMD64:
#   rdi = n     (long)
#   xmm0 = a    (double)
#   rsi = x     (double *)

scal:
    # Broadcast 'a' into all lanes of ymm0 (also spl to xmm for scalar tail)
    vunpcklpd   %xmm0, %xmm0, %xmm1     # xmm1 = {a, a}
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = {a, a, a, a}

    movq        %rdi, %r8                 # n
    movq        %rsi, %r9                 # base pointer of x
    cmpq        $8, %r8
    jl          .Ltail_scalar             # n < 8: do everything scalar/SSE
    cmpq        $16, %r8
    jl          .Lmid                     # 8 <= n < 16: use 2x4 unrolled part
    # n >= 16: main loop with 4 vectors (16 doubles) per iteration
    movq        %r8, %rcx                 # remaining count
.Lloop16:
    vmulpd      (%r9),      %ymm1, %ymm2
    vmulpd    32(%r9),      %ymm1, %ymm3
    vmulpd    64(%r9),      %ymm1, %ymm4
    vmulpd    96(%r9),      %ymm1, %ymm5
    vmovupd      %ymm2, (%r9)
    vmovupd      %ymm3, 32(%r9)
    vmovupd      %ymm4, 64(%r9)
    vmovupd      %ymm5, 96(%r9)
    addq        $128, %r9
    subq        $16,  %rcx
    cmpq        $16,  %rcx
    jge         .Lloop16
    testq       %rcx, %rcx
    jz          .Ldone                    # exact multiple of 16

    # rcx = remaining 1..15
    cmpq        $8, %rcx
    jl          .Ltail_scalar
.Lmid:
    # Handle 8-elements-in-two-chunks path: n in [8,16) or remainder in [8,16)
    # First vector of 4
    vmulpd      (%r9), %ymm1, %ymm2
    vmovupd     %ymm2, (%r9)
    addq        $32, %r9
    subq        $4, %rcx
.Lloop4:
    cmpq        $4, %rcx
    jl          .Ltail_scalar
    vmulpd      (%r9), %ymm1, %ymm2
    vmovupd     %ymm2, (%r9)
    addq        $32, %r9
    subq        $4, %rcx
    jge         .Lloop4                   # (never taken repeatedly, just fall through)
    # fall through when rcx < 4

    # fall into scalar tail
.Ltail_scalar:
    testq       %rcx, %rcx
    jz          .Ldone
    # scalar loop with SSE mulsd for remaining 1..3 elements
.Ltail_loop:
    mulsd       (%r9), %xmm0
    movsd       %xmm0, (%r9)
    vpunpckldq  %xmm0, %xmm0, %xmm0      # keep xmm0 = broadcast of a
    addq        $8, %r9
    subq        $1, %rcx
    jnz         .Ltail_loop
.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
