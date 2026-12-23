/* ni_flattening: x86-64 SysV, GNU as (AT&T syntax)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell j of q starts at byte offset 56*(j+2). With rax = 56*i:
 *   cell i-2 at rax+0,  i-1 at rax+56,  i at rax+112,
 *   i+1 at rax+168,     i+2 at rax+224.
 * Field offsets within a cell: u=+8, p=+32, gamma=+40.
 */

    .section .rodata
    .align 8
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lc025:  .double 0.25
.Lc1:    .double 1.0
.Lc0:    .double 0.0
.Leta:   .double 1e-99

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* constants */
    movsd   .Lc085(%rip), %xmm8        /* 0.85 */
    movsd   .Lc075(%rip), %xmm9        /* 0.75 */
    movsd   .Lc025(%rip), %xmm10       /* 0.25 */
    movsd   .Lc1(%rip),   %xmm11       /* 1.0  */
    movsd   .Lc0(%rip),   %xmm12       /* 0.0  */
    movsd   .Leta(%rip),  %xmm13       /* 1e-99 */

    movapd  %xmm8, %xmm14
    subsd   %xmm9, %xmm14              /* 0.85-0.75 (a denominator) */
    movapd  %xmm9, %xmm15
    subsd   %xmm10, %xmm15             /* 0.75-0.25 (Z denominator) */

    pcmpeqd %xmm7, %xmm7
    psrlq   $1, %xmm7                  /* abs mask 0x7fff...ffff in each lane */

    xorq    %rcx, %rcx                 /* i = 0 */

.Lloop:
    movq    %rcx, %rax
    imulq   $56, %rax, %rax            /* rax = 56*i */

    /* dp = |p[i+1] - p[i-1]| */
    movsd   200(%rsi,%rax), %xmm0
    subsd   88(%rsi,%rax), %xmm0
    andpd   %xmm7, %xmm0

    /* den = max(eta, |p[i+2] - p[i-2]|) */
    movsd   256(%rsi,%rax), %xmm1
    subsd   32(%rsi,%rax), %xmm1
    andpd   %xmm7, %xmm1
    maxsd   %xmm13, %xmm1

    /* b = dp / den */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* a = max(0, min(1, (0.85 - b)/(0.85-0.75))) */
    movapd  %xmm8, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm14, %xmm3
    minsd   %xmm11, %xmm3
    maxsd   %xmm12, %xmm3              /* xmm3 = a */

    /* Z = dp / (gamma_i * p_i) */
    movsd   152(%rsi,%rax), %xmm4      /* gamma_i */
    mulsd   144(%rsi,%rax), %xmm4      /* gamma_i * p_i */
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5              /* xmm5 = Z */

    /* zz = min(1, (0.75 - Z)/(0.75-0.25)) */
    movapd  %xmm9, %xmm4
    subsd   %xmm5, %xmm4
    divsd   %xmm15, %xmm4
    minsd   %xmm11, %xmm4

    /* f = max(a, zz) if u[i+1] < u[i], else 1 */
    maxsd   %xmm4, %xmm3               /* xmm3 = max(a, zz) */

    movsd   120(%rsi,%rax), %xmm6      /* u_i */
    ucomisd 176(%rsi,%rax), %xmm6      /* compare u_i with u_{i+1} */
    jbe     .Lone                      /* not (u_i > u_{i+1}) -> f = 1 */

    movsd   %xmm3, (%rdx,%rcx,8)
    jmp     .Lnext

.Lone:
    movsd   %xmm11, (%rdx,%rcx,8)

.Lnext:
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .note.GNU-stack,"",@progbits
