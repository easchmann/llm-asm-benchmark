/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * System V AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell k (k = -1 .. n) is stored at q + 56*(k+1) bytes:
 *   +0 density, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 energy
 *
 * Stack buffer c[b], b = 0 .. n+1, holds sound speed of cell b-1.
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

spark_shockdetect:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              /* n */
        mov     %rsi, %r13              /* q */
        mov     %rdx, %r14              /* shock */
        movapd  %xmm0, %xmm15           /* tiny */

        mov     %rsp, %rbp              /* save stack pointer for restore */
        lea     2(%r12), %rax           /* n+2 entries */
        shl     $3, %rax
        add     $15, %rax
        and     $-16, %rax
        sub     %rax, %rsp
        mov     %rsp, %rbx              /* c buffer */

        /* c[b] = sqrt(gamma*p / max(rho, tiny)) for b = 0 .. n+1 */
        xor     %ecx, %ecx
        lea     2(%r12), %r15
.Lc_loop:
        cmp     %r15, %rcx
        jae     .Lc_done
        mov     %rcx, %rax
        imul    $56, %rax, %rax
        lea     (%r13,%rax), %rdx       /* cell b-1 */
        movsd   (%rdx), %xmm0           /* rho */
        maxsd   %xmm15, %xmm0           /* max(rho, tiny) */
        movsd   32(%rdx), %xmm1         /* p */
        mulsd   40(%rdx), %xmm1         /* gamma * p */
        divsd   %xmm0, %xmm1            /* gamma*p / max(rho,tiny) */
        sqrtsd  %xmm1, %xmm1
        movsd   %xmm1, (%rbx,%rcx,8)
        inc     %rcx
        jmp     .Lc_loop
.Lc_done:

        /* shock[i] for i = 0 .. n-1 */
        xor     %ecx, %ecx
.Li_loop:
        cmp     %r12, %rcx
        jge     .Ldone

        mov     %rcx, %rax
        imul    $56, %rax, %rax
        lea     (%r13,%rax), %rdx       /* left cell (i-1); center = +56; right = +112 */

        /* pmin = min(pL, pC, pR) */
        movsd   32(%rdx), %xmm0         /* pL */
        movsd   88(%rdx), %xmm1         /* pC */
        minsd   %xmm1, %xmm0
        movsd   144(%rdx), %xmm1        /* pR */
        minsd   %xmm1, %xmm0

        /* cmin = min(cL, cC, cR) */
        movsd   (%rbx,%rcx,8), %xmm2
        minsd   8(%rbx,%rcx,8), %xmm2
        minsd   16(%rbx,%rcx,8), %xmm2

        /* grad = |0.5 * (pR - pL)| ; test grad >= 0.5 * pmin */
        movsd   144(%rdx), %xmm5
        subsd   32(%rdx), %xmm5
        mulsd   .LChalf(%rip), %xmm5
        andpd   .LCabs(%rip), %xmm5
        mulsd   .LChalf(%rip), %xmm0    /* 0.5 * pmin */
        ucomisd %xmm0, %xmm5            /* flags for xmm5 vs xmm0 */
        jb      .Lzero                  /* grad < 0.5*pmin (or NaN) */

        /* div = 0.5 * (uR - uL) ; test -(0.1*cmin) >= div */
        movsd   120(%rdx), %xmm3        /* uR */
        subsd   8(%rdx), %xmm3          /* uR - uL */
        mulsd   .LChalf(%rip), %xmm3    /* div */
        movsd   .LCtenth(%rip), %xmm4
        mulsd   %xmm2, %xmm4            /* 0.1 * cmin */
        pxor    %xmm6, %xmm6
        subsd   %xmm4, %xmm6            /* -(0.1*cmin) */
        ucomisd %xmm3, %xmm6            /* flags for xmm6 vs div */
        jb      .Lzero                  /* -(0.1*cmin) < div (or NaN) */

        movq    $1, (%r14,%rcx,8)
        jmp     .Lnext
.Lzero:
        movq    $0, (%r14,%rcx,8)
.Lnext:
        inc     %rcx
        jmp     .Li_loop

.Ldone:
        mov     %rbp, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align  16
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LChalf:
        .double 0.5
.LCtenth:
        .double 0.1

        .section .note.GNU-stack,"",@progbits
