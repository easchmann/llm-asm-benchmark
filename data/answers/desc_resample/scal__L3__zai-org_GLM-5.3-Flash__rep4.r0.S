# void scal(long n, double a, double *x)
# Multiplies each element of x[0..n-1] by a, in place.
# System V AMD64: n in %rdi, a in %xmm0, x in %rsi... actually x in %rdx
#   long n  -> %rdi
#   double a -> %xmm0
#   double *x -> %rdx
# Uses AVX (256-bit FLOP-free multiply). No AVX-512. No calls.

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Broadcast a into all lanes of %ymm0
    vbroadcastsd    %xmm0, %ymm0

.Lvector_loop:
    cmp     $4, %rdi            # any full vectors of 4 doubles left?
    jb      .Ltail
    vmulpd  (%rdx), %ymm0, %ymm1
    vmovupd %ymm1, (%rdx)
    add     $32, %rdx           # advance 4 doubles
    sub     $4, %rdi
    jnz     .Lvector_loop

.Ltail:
    test    %rdi, %rdi
    jz      .Ldone
    # Handle remaining 1..3 elements with scalar double ops
.Lscalar_loop:
    vmulsd  (%rdx), %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx)
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.Lend_scal:
    .size   scal, .Lend_scal - scal
