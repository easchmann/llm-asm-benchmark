    .text
    .p2align 4
    .globl  ni_flattening
    .type   ni_flattening, @function
/* void ni_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat                                    */
ni_flattening:
    test    %rdi, %rdi
    jle     .Ldone
    movsd   .LC_tiny(%rip), %xmm8     /* 1e-99                     */
    movsd   .LC_085(%rip),  %xmm9     /* 0.85                      */
    movsd   .LC_010(%rip),  %xmm10    /* 0.10                      */
    movsd   .LC_075(%rip),  %xmm11    /* 0.75                      */
    movsd   .LC_050(%rip),  %xmm12    /* 0.50                      */
    movsd   .LC_1(%rip),    %xmm13    /* 1.0                       */
    movsd   .LC_abs(%rip),  %xmm14    /* absolute-value mask       */
    xor     %eax, %eax                /* byte offset 56*i          */
    imul    $56, %rdi, %r8            /* loop limit 56*n           */
    mov     %rdx, %r9                 /* running flat pointer      */
    .p2align 4
.Lloop:
    /* d = |p[i+1] - p[i-1]| */
    movsd   200(%rsi,%rax), %xmm0
    subsd   88(%rsi,%rax),  %xmm0
    andpd   %xmm14, %xmm0
    /* den = max(|p[i+2] - p[i-2]|, 1e-99) */
    movsd   256(%rsi,%rax), %xmm1
    subsd   32(%rsi,%rax),  %xmm1
    andpd   %xmm14, %xmm1
    maxsd   %xmm8,  %xmm1
    /* b = d / den */
    movaps  %xmm0,  %xmm2
    divsd   %xmm1,  %xmm2
    /* z = d / (gamma[i] * p[i]) */
    movsd   152(%rsi,%rax), %xmm3
    mulsd   144(%rsi,%rax), %xmm3
    movaps  %xmm0,  %xmm4
    divsd   %xmm3,  %xmm4
    /* w1 = clamp((0.85 - b) / 0.10, 0, 1) */
    movaps  %xmm9,  %xmm5
    subsd   %xmm2,  %xmm5
    divsd   %xmm10, %xmm5
    xorpd   %xmm6,  %xmm6
    maxsd   %xmm6,  %xmm5
    minsd   %xmm13, %xmm5
    /* w2 = min((0.75 - z) / 0.50, 1) */
    movaps  %xmm11, %xmm6
    subsd   %xmm4,  %xmm6
    divsd   %xmm12, %xmm6
    minsd   %xmm13, %xmm6
    /* f = min(max(w1, w2), 1) */
    maxsd   %xmm6,  %xmm5
    minsd   %xmm13, %xmm5
    /* mask = (u[i+1] < u[i]), result = mask ? f : 1.0 */
    movsd   176(%rsi,%rax), %xmm6     /* u[i+1]                    */
    movsd   120(%rsi,%rax), %xmm7     /* u[i]                      */
    cmpltsd %xmm7,  %xmm6
    andpd   %xmm6,  %xmm5
    andnpd  %xmm13, %xmm6
    orpd    %xmm6,  %xmm5
    movsd   %xmm5, (%r9)
    add     $56, %rax
    add     $8,  %r9
    cmp     %r8, %rax
    jb      .Lloop
.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.LC_abs:  .quad   0x7fffffffffffffff
.LC_tiny: .double 1e-99
.LC_085:  .double 0.85
.LC_010:  .double 0.1
.LC_075:  .double 0.75
.LC_050:  .double 0.5
.LC_1:    .double 1.0

    .section .note.GNU-stack,"",@progbits
