/* spark_flattening: x86-64 SysV AT&T assembly implementation */

        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .align 8
c_1e_99:
        .double 1e-99
c_zero:
        .double 0.0
c_one:
        .double 1.0
c_085:
        .double 0.85
c_075:
        .double 0.75
c_denom1:
        .double 0.1
c_denom2:
        .double 0.5

        .text
        .globl  spark_flattening
        .type   spark_flattening,@function

/*
 * Compute value(j) into %xmm0.
 * Input: %r9 holds signed cell index j (64-bit).
 * %r12 holds r_base = q + 168 (pointer to density field of cell 0).
 * Scratch: %rax, %rcx, %xmm0-%xmm7.
 * Does not touch %r9, %r12, %r13, %r14, %rdx, %rsi.
 */
        .macro CVAL
        /* p(j-2) -> xmm1 */
        leaq    -2(%r9), %rax
        imulq   $56, %rax, %rcx
        addq    %r12, %rcx
        movsd   32(%rcx), %xmm1

        /* p(j+2) -> xmm2 */
        leaq    2(%r9), %rax
        imulq   $56, %rax, %rcx
        addq    %r12, %rcx
        movsd   32(%rcx), %xmm2

        /* denom = |p(j+2)-p(j-2)|, clamped to >=1e-99 */
        subsd   %xmm1, %xmm2
        andpd   abs_mask(%rip), %xmm2
        maxsd   c_1e_99(%rip), %xmm2

        /* p(j-1), vx(j-1) -> xmm3, xmm4 */
        leaq    -1(%r9), %rax
        imulq   $56, %rax, %rcx
        addq    %r12, %rcx
        movsd   32(%rcx), %xmm3
        movsd   8(%rcx), %xmm4

        /* p(j+1), vx(j+1) -> xmm5, xmm6 */
        leaq    1(%r9), %rax
        imulq   $56, %rax, %rcx
        addq    %r12, %rcx
        movsd   32(%rcx), %xmm5
        movsd   8(%rcx), %xmm6

        /* d = |p(j+1)-p(j-1)| -> xmm5 */
        subsd   %xmm3, %xmm5
        andpd   abs_mask(%rip), %xmm5

        /* beta = d/denom -> xmm1 */
        movsd   %xmm5, %xmm1
        divsd   %xmm2, %xmm1

        /* p(j) -> xmm7, gamma(j) -> xmm0 */
        imulq   $56, %r9, %rcx
        addq    %r12, %rcx
        movsd   32(%rcx), %xmm7
        movsd   40(%rcx), %xmm0

        /* xmm0 = gamma*p(j) ; z = d/(gamma*p(j)) -> xmm2 */
        mulsd   %xmm7, %xmm0
        movsd   %xmm5, %xmm2
        divsd   %xmm0, %xmm2

        /* if vx(j+1) < vx(j-1) : xmm6 < xmm4 */
        comisd  %xmm4, %xmm6
        jb      1f
        movsd   c_one(%rip), %xmm0
        jmp     2f
1:
        /* val1 = clamp((0.85-beta)/0.1, 0, 1) -> xmm0 */
        movsd   c_085(%rip), %xmm0
        subsd   %xmm1, %xmm0
        divsd   c_denom1(%rip), %xmm0
        maxsd   c_zero(%rip), %xmm0
        minsd   c_one(%rip), %xmm0

        /* val2 = min((0.75-z)/0.5, 1) -> xmm3 */
        movsd   c_075(%rip), %xmm3
        subsd   %xmm2, %xmm3
        divsd   c_denom2(%rip), %xmm3
        minsd   c_one(%rip), %xmm3

        /* value = max(val1, val2) -> xmm0 */
        maxsd   %xmm3, %xmm0
2:
        .endm

spark_flattening:
        push    %r12
        push    %r13
        push    %r14

        movq    %rdi, %r13        /* n */
        leaq    168(%rsi), %r12   /* r_base = q + 168 */

        xorq    %r14, %r14        /* i = 0 */

.Lloop:
        cmpq    %r13, %r14
        jge     .Lend

        leaq    -1(%r14), %r9
        CVAL
        movsd   %xmm0, %xmm8

        movq    %r14, %r9
        CVAL
        minsd   %xmm0, %xmm8

        leaq    1(%r14), %r9
        CVAL
        minsd   %xmm0, %xmm8

        movsd   %xmm8, (%rdx, %r14, 8)

        incq    %r14
        jmp     .Lloop

.Lend:
        pop     %r14
        pop     %r13
        pop     %r12
        ret

        .size   spark_flattening, .-spark_flattening
