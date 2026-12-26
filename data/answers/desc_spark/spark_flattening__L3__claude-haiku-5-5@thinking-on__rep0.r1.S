/*
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64 ABI:  rdi = n, rsi = q, rdx = flat
 *
 * Cell c (c = -3 .. n+2) lives at byte offset 56*(c+3) in q.
 * Within a cell: +0 density, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e.
 *
 * Register use in the main loop:
 *   rcx  = i
 *   r8   = 56*i, so cell i+e, variable v is at (56*e + 8*(21+v))(%rsi,%r8,1)
 *   xmm15 = running minimum (starts at 1.0)
 *
 * Only caller-saved registers are used (rcx, r8, xmm0-xmm15 scratch),
 * so no callee-saved registers need to be preserved.
 *
 * Because every per-j value is <= 1, starting the minimum at 1.0 and
 * skipping j whose condition is false gives the same result as using 1.
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/*
 * JTERM K : compute the flattening value for j = i + K and fold it into xmm15.
 *   K is -1, 0 or 1.
 */
        .macro JTERM K
        # d = |p(j+1) - p(j-1)|
        movsd   (56*(\K+1)+200)(%rsi,%r8,1), %xmm0
        subsd   (56*(\K-1)+200)(%rsi,%r8,1), %xmm0
        andpd   %xmm6, %xmm0

        # den = max(|p(j+2) - p(j-2)|, 1e-99)
        movsd   (56*(\K+2)+200)(%rsi,%r8,1), %xmm1
        subsd   (56*(\K-2)+200)(%rsi,%r8,1), %xmm1
        andpd   %xmm6, %xmm1
        maxsd   %xmm8, %xmm1

        # beta = d / den -> xmm2
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2

        # z = d / (gamma(j) * p(j)) -> xmm4
        movsd   (56*(\K)+200)(%rsi,%r8,1), %xmm3
        mulsd   (56*(\K)+208)(%rsi,%r8,1), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4

        # Condition: u(j+1) < u(j-1); otherwise the value is 1 (no effect).
        movsd   (56*(\K+1)+176)(%rsi,%r8,1), %xmm3
        ucomisd (56*(\K-1)+176)(%rsi,%r8,1), %xmm3
        jae     .Lskip\@

        # v1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1) -> xmm5
        movapd  %xmm12, %xmm5
        subsd   %xmm2, %xmm5
        divsd   %xmm14, %xmm5
        maxsd   %xmm9, %xmm5
        minsd   %xmm10, %xmm5

        # v2 = min((0.75 - z) / 0.5, 1) -> xmm3
        movapd  %xmm11, %xmm3
        subsd   %xmm4, %xmm3
        divsd   %xmm13, %xmm3
        minsd   %xmm10, %xmm3

        # value = max(v1, v2); acc = min(acc, value)
        maxsd   %xmm3, %xmm5
        minsd   %xmm5, %xmm15
.Lskip\@:
        .endm

        .p2align 4
spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        # constants
        movsd   .LC085(%rip), %xmm12        # 0.85
        movsd   .LC075(%rip), %xmm11        # 0.75
        movsd   .LC1(%rip),   %xmm10        # 1.0
        movsd   .LC0(%rip),   %xmm9         # 0.0
        movsd   .LCTINY(%rip), %xmm8        # 1e-99
        movsd   .LC05(%rip),  %xmm13        # 0.5
        movapd  %xmm12, %xmm14
        subsd   %xmm11, %xmm14              # 0.85 - 0.75 (exact)
        movapd  .LCABS(%rip), %xmm6         # |x| mask

        xorl    %ecx, %ecx                  # i = 0
        xorl    %r8d, %r8d                  # 56*i = 0

.Lloop:
        movsd   .LC1(%rip), %xmm15          # acc = 1.0

        JTERM   -1
        JTERM   0
        JTERM   1

        movsd   %xmm15, (%rdx,%rcx,8)       # flat[i] = acc

        incq    %rcx
        addq    $56, %r8
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret

        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.LCABS:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC085:
        .double 0.85
.LC075:
        .double 0.75
.LC1:
        .double 1.0
.LC0:
        .double 0.0
.LC05:
        .double 0.5
.LCTINY:
        .double 1e-99

        .section .note.GNU-stack,"",@progbits
