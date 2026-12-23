/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Lower triangular matrix-vector product.  L is n x n, row-major,
 * only the entries with j <= i are part of the matrix and only those
 * are read.
 *
 * System V AMD64 ABI:  rdi = n, rsi = L, rdx = x, rcx = y
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        lea     r10, (,%rdi,8)            /* r10 = row stride in bytes = 8*n */
        xor     r8, r8                    /* r8  = i = 0 */

        .p2align 4
.Lrow:
        lea     r9, 1(%r8)                /* r9 = i+1 = length of this dot product */
        xor     eax, eax                  /* byte offset into the row / into x */

        cmp     r9, 4
        jb      .Lsmall

        /* r11 = number of 4 element vectors, r9 = number of trailing scalars */
        mov     r11, r9
        shr     r11, 2
        and     r9, 3

        vxorpd  ymm0, ymm0, ymm0          /* accumulator 0 */
        vxorpd  ymm1, ymm1, ymm1          /* accumulator 1 */

        test    r11, 1
        jz      .Lpair_check

        /* peel one vector so the pair loop always runs an even count */
        vmovupd ymm2, (%rsi)
        vmovupd ymm3, (%rdx)
        vmulpd  ymm2, ymm2, ymm3
        vaddpd  ymm0, ymm0, ymm2
        add     rax, 32
        dec     r11

.Lpair_check:
        test    r11, r11
        jz      .Lreduce

        .p2align 4
.Lpair_loop:
        vmovupd ymm2, (%rsi,%rax)
        vmovupd ymm3, (%rdx,%rax)
        vmulpd  ymm2, ymm2, ymm3
        vaddpd  ymm0, ymm0, ymm2

        vmovupd ymm2, 32(%rsi,%rax)
        vmovupd ymm3, 32(%rdx,%rax)
        vmulpd  ymm2, ymm2, ymm3
        vaddpd  ymm1, ymm1, ymm2

        add     rax, 64
        sub     r11, 2
        jnz     .Lpair_loop

.Lreduce:
        vaddpd          ymm0, ymm0, ymm1
        vextractf128    xmm1, ymm0, 1
        vaddpd          xmm0, xmm0, xmm1
        vunpckhpd       xmm1, xmm0, xmm0
        vaddsd          xmm0, xmm0, xmm1
        jmp     .Ltail

.Lsmall:
        vxorpd  xmm0, xmm0, xmm0

.Ltail:
        test    r9, r9
        jz      .Lstore

.Ltail_loop:
        vmovsd  xmm2, (%rsi,%rax)
        vmovsd  xmm3, (%rdx,%rax)
        vmulsd  xmm2, xmm2, xmm3
        vaddsd  xmm0, xmm0, xmm2
        add     rax, 8
        dec     r9
        jnz     .Ltail_loop

.Lstore:
        vmovsd  (%rcx), xmm0
        add     rcx, 8
        add     rsi, r10
        inc     r8
        cmp     r8, rdi
        jb      .Lrow

        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
