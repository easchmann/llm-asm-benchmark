# void scal(long n, double a, double *x)
#   rdi = n   (>= 1)
#   xmm0 = a
#   rsi = x   (in/out, n doubles)
#
# Multiplies each element of x by a, in place.
# Uses AVX (unaligned vector loads/stores, 4x ymm main loop,
# then 1x ymm loop, then scalar remainder). No AVX-512.

    .text
    .globl scal
    .type  scal, @function
scal:
    # Broadcast the scalar to all lanes of ymm0.
    vbroadcastsd %xmm0, %ymm0

    movq %rdi, %rcx          # rcx = remaining element count
    movq %rsi, %rdx          # rdx = current pointer

    # ---- main loop: 16 doubles (4 x 32 bytes) per iteration ----
    cmpq $16, %rcx
    jb .Lvec1
.Lvec4:
    vmulpd    (%rdx),  %ymm0, %ymm1
    vmulpd  32(%rdx),  %ymm0, %ymm2
    vmulpd  64(%rdx),  %ymm0, %ymm3
    vmulpd  96(%rdx),  %ymm0, %ymm4
    vmovupd %ymm1,   (%rdx)
    vmovupd %ymm2, 32(%rdx)
    vmovupd %ymm3, 64(%rdx)
    vmovupd %ymm4, 96(%rdx)
    addq $128, %rdx
    subq $16, %rcx
    cmpq $16, %rcx
    jae  .Lvec4

    # ---- loop: 4 doubles (1 ymm) per iteration ----
.Lvec1:
    cmpq $4, %rcx
    jb .Lscalar
.Lvec1_loop:
    vmulpd  (%rdx), %ymm0, %ymm1
    vmovupd %ymm1,  (%rdx)
    addq $32, %rdx
    subq $4, %rcx
    cmpq $4, %rcx
    jae  .Lvec1_loop

    # ---- scalar remainder: fewer than 4 elements left ----
.Lscalar:
    testq %rcx, %rcx
    je .Ldone
.Lscalar_loop:
    vmulsd (%rdx), %xmm0, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rdx
    decq %rcx
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
