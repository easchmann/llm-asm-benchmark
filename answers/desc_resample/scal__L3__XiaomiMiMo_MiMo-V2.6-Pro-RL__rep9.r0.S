/*
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:  n -> rdi,  a -> xmm0,  x -> rsi
 *
 * Multiplies each of the n doubles in x by a, in place.
 * Uses AVX2 for 4-wide work, AVX/SSE2 for the 2- and 1-wide remainders.
 * Loop-safe for any n >= 1 and any pointer alignment.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi             # nothing to do if n <= 0 (n >= 1 by contract)
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm1      # ymm1 = (a, a, a, a)     [AVX2, VEX.256]
        vmovddup %xmm0, %xmm0          # xmm0 = (a, a)           [AVX]

        movq    %rdi, %rcx             # rcx = remaining element count

        cmpq    $4, %rcx
        jb      .Ltail2

        .p2align 4
.Lloop4:                               # process 4 doubles per iteration
        vmovupd (%rsi), %ymm2          # unaligned load: x[i .. i+3]
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4

.Ltail2:                               # process 2 doubles if left
        cmpq    $2, %rcx
        jb      .Ltail1
        vmovupd (%rsi), %xmm2
        vmulpd  %xmm0, %xmm2, %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
        subq    $2, %rcx

.Ltail1:                               # process the last single element, if any
        testq   %rcx, %rcx
        jz      .Ldone
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)

.Ldone:
        vzeroupper                      # avoid AVX->SSE transition penalties in caller
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
