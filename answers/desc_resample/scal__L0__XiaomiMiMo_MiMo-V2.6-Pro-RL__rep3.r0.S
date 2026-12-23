/*
 * void scal(long n, double a, double *x)
 *
 *   for (long i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64:  n -> %rdi,  a -> %xmm0,  x -> %rsi
 *
 * Strategy: broadcast the scalar a into a ymm register, then multiply
 * 4 doubles at a time with AVX (256-bit, 128 bytes per trip in the inner
 * loop so the loop overhead is amortized). Whatever is left over is done
 * with 128-bit (2 doubles) and scalar (1 double) operations. All accesses
 * are done with unaligned forms, so x needs no special alignment, and no
 * element outside x[0..n) is ever read or written. Register %xmm0[0] still
 * holds a after the broadcast, so the scalar tail can use it directly.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        vbroadcastsd %xmm0, %ymm0          # ymm0 = [a a a a]; xmm0[0] still = a

        movq    %rdi, %rax
        andl    $3, %eax                   # eax = n & 3   -> tail elements (0..3)

        movq    %rdi, %rcx
        shrq    $2, %rcx                   # rcx = n >> 2  -> 4-element blocks
        movq    %rcx, %rdx
        andl    $3, %edx                   # edx = blocks & 3 -> prologue blocks
        shrq    $2, %rcx                   # rcx = loop trips (16 elements each)

        /* up to three 4-element blocks */
        testq   %rdx, %rdx
        jz      .Lcheck
.Lblock:
        vmulpd  (%rsi), %ymm0, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        decq    %rdx
        jnz     .Lblock

.Lcheck:
        testq   %rcx, %rcx
        jz      .Ltail
        .p2align 4

        /* main loop: 16 doubles per trip */
.Lloop16:
        vmulpd   0(%rsi), %ymm0, %ymm1
        vmulpd  32(%rsi), %ymm0, %ymm2
        vmulpd  64(%rsi), %ymm0, %ymm3
        vmulpd  96(%rsi), %ymm0, %ymm4
        vmovupd %ymm1,   0(%rsi)
        vmovupd %ymm2,  32(%rsi)
        vmovupd %ymm3,  64(%rsi)
        vmovupd %ymm4,  96(%rsi)
        addq    $128, %rsi
        decq    %rcx
        jnz     .Lloop16

        /* 0..3 remaining elements */
.Ltail:
        cmpq    $2, %rax
        jb      .Lsingle
        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1        # xmm0 = [a a]
        vmovupd %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax

.Lsingle:
        testq   %rax, %rax
        jz      .Lout
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1        # xmm0[0] = a
        vmovsd  %xmm1, (%rsi)

.Lout:
        vzeroupper                          # avoid AVX/SSE transition penalties
        ret
        .size   scal, .-scal

        .section        .note.GNU-stack,"",@progbits
