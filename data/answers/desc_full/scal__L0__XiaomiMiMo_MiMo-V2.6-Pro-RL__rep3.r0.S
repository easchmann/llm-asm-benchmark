/*
 * void scal(long n, double a, double *x);
 *   rdi = n (>= 1), xmm0 = a, rsi = x
 *   x[i] = a * x[i] for i = 0 .. n-1
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses SSE2 + AVX (no AVX-512), calls no other function.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = number of 4-double groups  */
        je      .Ltail                  /* fewer than 4 elements            */

        vbroadcastsd %xmm0, %ymm1       /* ymm1 = (a, a, a, a)              */

        .p2align 4
.Lvloop:
        vmulpd  (%rsi), %ymm1, %ymm2    /* unaligned loads/stores are fine  */
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        subq    $1, %rcx
        jne     .Lvloop

.Ltail:
        movq    %rdi, %rcx
        andq    $3, %rcx                /* remaining elements: n mod 4      */
        testb   $2, %cl
        je      .Lodd

        unpcklpd %xmm0, %xmm0           /* xmm0 = (a, a)                    */
        movupd  (%rsi), %xmm2
        mulpd   %xmm0, %xmm2
        movupd  %xmm2, (%rsi)
        addq    $16, %rsi

.Lodd:
        testb   $1, %cl
        je      .Ldone

        movsd   (%rsi), %xmm1           /* low lane of xmm0 is still a      */
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (%rsi)

.Ldone:
        vzeroupper                      /* leave the AVX state clean        */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
