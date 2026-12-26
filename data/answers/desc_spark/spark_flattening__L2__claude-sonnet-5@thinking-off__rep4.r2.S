.text
.globl spark_flattening
.type spark_flattening,@function

/*
 * void spark_flattening(long n, const double *q, double *flat)
 * rdi = n, rsi = q, rdx = flat
 *
 * Cell layout: 7 doubles per cell: idx0=rho idx1=u idx2=v idx3=w idx4=p idx5=gamma idx6=e
 * pointer to cell index k (k from -3 to n+2): q + 56*(k+3)
 *
 * f_j formula:
 *   dp = abs(p(j+1) - p(j-1))
 *   b  = dp / max(eta, abs(p(j+2) - p(j-2)))
 *   Z  = dp / (gamma_j * p_j)
 *   a  = clamp01((0.85 - b) / 0.10)
 *   if u(j+1) < u(j-1):
 *       f = max(a, clamp01((0.75 - Z) / 0.50))
 *   else:
 *       f = 1.0
 *
 * flat_i = min(f(i-1), f(i), f(i+1))
 */

spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $8, %rsp

    test %rdi, %rdi
    jle .Lret

    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14

    mov $-1, %rbp
    call .Lcompute_f
    movapd %xmm0, %xmm14

    xor %rbp, %rbp
    call .Lcompute_f
    movapd %xmm0, %xmm15

    xor %rbx, %rbx

.Lloop_i:
    cmp %r12, %rbx
    jge .Lret

    lea 1(%rbx), %rbp
    call .Lcompute_f

    movapd %xmm14, %xmm1
    minsd  %xmm15, %xmm1
    minsd  %xmm0,  %xmm1

    movsd %xmm1, (%r14,%rbx,8)

    movapd %xmm15, %xmm14
    movapd %xmm0,  %xmm15

    inc %rbx
    jmp .Lloop_i

.Lret:
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

/*
 * .Lcompute_f: compute f_j for j given in rbp (signed 64-bit index)
 * Preserved: r12,r13,r14,rbx,rbp,xmm14,xmm15
 * Returns result in xmm0.
 * Clobbers: rax, xmm0-xmm13
 */
.Lcompute_f:
    lea -2(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm1

    lea -1(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm2
    movsd 8(%r13,%rax,1),  %xmm6

    lea 0(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm3
    movsd 40(%r13,%rax,1), %xmm7

    lea 1(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm4
    movsd 8(%r13,%rax,1),  %xmm5

    lea 2(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm9

    movsd %xmm4, %xmm0
    subsd %xmm2, %xmm0
    andpd .Labsmask(%rip), %xmm0

    movsd %xmm9, %xmm10
    subsd %xmm1, %xmm10
    andpd .Labsmask(%rip), %xmm10

    movsd .Leta(%rip), %xmm11
    maxsd %xmm10, %xmm11

    movsd %xmm0, %xmm12
    divsd %xmm11, %xmm12

    movsd %xmm7, %xmm13
    mulsd %xmm3, %xmm13
    movsd %xmm0, %xmm1
    divsd %xmm13, %xmm1

    movsd .Lc085(%rip), %xmm2
    subsd %xmm12, %xmm2
    movsd .Lc010(%rip), %xmm3
    divsd %xmm3, %xmm2
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm2

    comisd %xmm6, %xmm5
    jb .Lf_branch

    movsd .Lone(%rip), %xmm0
    ret

.Lf_branch:
    movsd .Lc075(%rip), %xmm4
    subsd %xmm1, %xmm4
    movsd .Lc050(%rip), %xmm5
    divsd %xmm5, %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    movsd .Lone(%rip), %xmm5
    minsd %xmm5, %xmm4

    movsd %xmm2, %xmm0
    maxsd %xmm4, %xmm0
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Leta:   .double 1e-99
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lc010:  .double 0.10
.Lc050:  .double 0.50
.Lone:   .double 1.0
