    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

// spark_shockdetect(long n, const double *q, double tiny, long *shock)
// rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                // align stack to 16 bytes (6 pushes + 8 = 56, then +8 = 64)

    mov     %rdi, %r10              // n
    mov     %rsi, %r11              // q
    mov     %rdx, %r12              // shock

    // constants we'll need
    movsd   %xmm0, %xmm14           // tiny
    movsd   .Lhalf(%rip), %xmm13    // 0.5
    movsd   .Ltenth(%rip), %xmm12   // 0.1
    movsd   .Ldblmax(%rip), %xmm11  // DBL_MAX

    xor     %r13, %r13              // i = 0
.Lloop:
    cmp     %r10, %r13
    jge     .Lend

    // minp, minc init to DBL_MAX
    movsd   %xmm11, %xmm9           // minp
    movsd   %xmm11, %xmm10          // minc

    // loop ii from i-1 to i+1
    lea     -1(%r13), %r14          // ii = i-1 (as signed)
    mov     $3, %r15d               // counter
.Linner:
    // compute address of cell ii: q + 7*(ii+1)*8 + 0 .. 6
    lea     1(%r14), %rax           // ii+1
    imul    $56, %rax, %rax         // * 7 doubles * 8 bytes
    add     %r11, %rax              // base pointer for cell

    // load pressure (index 4)
    movsd   32(%rax), %xmm0         // p = Q(ii, PRES)
    ucomisd %xmm0, %xmm9            // minp = min(minp, p)
    jb      .Lskip_p
    movsd   %xmm0, %xmm9
.Lskip_p:

    // compute sound speed: sqrt(gamma * p / max(rho, tiny))
    movsd   (%rax), %xmm1           // rho = Q(ii, DENS)
    ucomisd %xmm14, %xmm1           // rho > tiny?
    ja      .Luse_rho
    movsd   %xmm14, %xmm1           // use tiny
.Luse_rho:
    movsd   48(%rax), %xmm2         // gamma = Q(ii, GAMC)
    mulsd   %xmm0, %xmm2            // gamma * p
    divsd   %xmm1, %xmm2            // / max(rho, tiny)
    sqrtsd  %xmm2, %xmm0            // c = sqrt(...)
    ucomisd %xmm0, %xmm10           // minc = min(minc, c)
    jb      .Lskip_c
    movsd   %xmm0, %xmm10
.Lskip_c:

    inc     %r14
    dec     %r15d
    jnz     .Linner

    // Compute divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX))
    // Q(i+1, VELX) index: cell i+1, field VELX=1 -> offset 8
    // Q(i-1, VELX) offset similarly
    lea     1(%r13), %rax           // i+1
    imul    $56, %rax, %rax
    add     %r11, %rax
    movsd   8(%rax), %xmm0          // Q(i+1,1)

    lea     -1(%r13), %rax          // i-1
    imul    $56, %rax, %rax
    add     %r11, %rax
    movsd   8(%rax), %xmm1          // Q(i-1,1)

    subsd   %xmm1, %xmm0            // diff
    mulsd   %xmm13, %xmm0           // *0.5
    // now xmm0 = divv

    // Compute gradp = 0.5 * (Q(i+1,PRES) - Q(i-1,PRES))
    lea     1(%r13), %rax
    imul    $56, %rax, %rax
    add     %r11, %rax
    movsd   32(%rax), %xmm1         // Q(i+1,PRES)

    lea     -1(%r13), %rax
    imul    $56, %rax, %rax
    add     %r11, %rax
    movsd   32(%rax), %xmm2         // Q(i-1,PRES)

    subsd   %xmm2, %xmm1            // diff
    mulsd   %xmm13, %xmm1           // *0.5
    // gradp = |gradp|
    andpd   .Labsmask(%rip), %xmm1

    // condition 1: gradp >= 0.5 * minp
    movsd   %xmm13, %xmm3
    mulsd   %xmm9, %xmm3            // 0.5 * minp
    ucomisd %xmm3, %xmm1
    jb      .Lset_zero               // gradp < 0.5*minp -> false

    // condition 2: -(0.1 * minc) >= divv
    movsd   %xmm12, %xmm3
    mulsd   %xmm10, %xmm3           // 0.1 * minc
    xorpd   %xmm4, %xmm4
    subsd   %xmm3, %xmm4            // -(0.1*minc)
    ucomisd %xmm0, %xmm4            // compare -(...) >= divv?
    jb      .Lset_zero

    // both true -> shock[i]=1
    movq    $1, %rax
    jmp     .Lstore

.Lset_zero:
    xor     %rax, %rax
.Lstore:
    mov     %rax, (%r12,%r13,8)

    inc     %r13
    jmp     .Lloop

.Lend:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.section .rodata
.align 8
.Lhalf:    .double 0.5
.Ltenth:   .double 0.1
.Ldblmax:  .double 1.7976931348623157e+308
.Labsmask: .octa 0x7fffffffffffffff
