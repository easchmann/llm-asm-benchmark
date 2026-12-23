    .text
    .globl  scal
    .type   scal, @function
scal:
    /* a is in xmm0; duplicate it into all four lanes of ymm0.
       After this, xmm0 = [a, a] also serves the 128-bit/scalar tails. */
    vbroadcastsd    %xmm0, %ymm0
    movq            %rdi, %rcx          /* rcx = remaining element count */

    /* Stage A: 16 elements per iteration, 4x unrolled ymm */
    cmpq            $16, %rcx
    jb              .Lvec4

    .p2align 4
.Lmain16:
    vmovupd         (%rsi), %ymm1
    vmovupd         32(%rsi), %ymm2
    vmovupd         64(%rsi), %ymm3
    vmovupd         96(%rsi), %ymm4
    vmulpd          %ymm0, %ymm1, %ymm1
    vmulpd          %ymm0, %ymm2, %ymm2
    vmulpd          %ymm0, %ymm3, %ymm3
    vmulpd          %ymm0, %ymm4, %ymm4
    vmovupd         %ymm1, (%rsi)
    vmovupd         %ymm2, 32(%rsi)
    vmovupd         %ymm3, 64(%rsi)
    vmovupd         %ymm4, 96(%rsi)
    addq            $128, %rsi
    subq            $16, %rcx
    cmpq            $16, %rcx
    jae             .Lmain16

    /* Stage B: 4 elements per iteration (rcx is 0..15 here) */
.Lvec4:
    cmpq            $4, %rcx
    jb              .Lrem2

.Lvec4loop:
    vmovupd         (%rsi), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi)
    addq            $32, %rsi
    subq            $4, %rcx
    cmpq            $4, %rcx
    jae             .Lvec4loop

    /* Stage C: 2-element remainder if bit 1 of the count is set */
.Lrem2:
    testq           $2, %rcx
    jz              .Lrem1
    vmovupd         (%rsi), %xmm1
    vmulpd          %xmm0, %xmm1, %xmm1
    vmovupd         %xmm1, (%rsi)
    addq            $16, %rsi

    /* Stage D: scalar remainder if bit 0 of the count is set */
.Lrem1:
    testq           $1, %rcx
    jz              .Ldone
    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rsi)

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
