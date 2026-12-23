/* call-id: 645400 */
        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .align 8
eta_c:
        .double 1e-99
c085:
        .double 0.85
c075:
        .double 0.75
c010:
        .double 0.10
c050:
        .double 0.50
c1:
        .double 1.0
c0:
        .double 0.0

        .text
        .globl spark_flattening
        .type spark_flattening,@function

/*
   void spark_flattening(long n, const double *q, double *flat)

   Arguments on entry:
     rdi = n
     rsi = q
     rdx = flat

   We use only caller-saved GPRs (rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11)
   so no callee-saved register needs to be preserved except rbp/rsp handling.

   Register usage across the function:
     rdi = n              (kept throughout)
     rsi = q               (kept throughout)
     r10 = flat            (moved from rdx near the start)
     r9  = buf             (stack scratch array base pointer, n+2 doubles)
     r11 = j               (loop variable for first loop, from -1 to n)
     r8  = k = j+1         (index into buf, from 0 to n+1)
*/

spark_flattening:
        push    %rbp
        mov     %rsp, %rbp

        mov     %rdx, %r10          /* r10 = flat */

        /* allocate buf of (n+2) doubles on the stack, 16-byte aligned */
        mov     %rdi, %rax
        add     $2, %rax
        shl     $3, %rax            /* rax = (n+2)*8 */
        add     $15, %rax
        and     $-16, %rax
        sub     %rax, %rsp
        mov     %rsp, %r9           /* r9 = buf */

        /* ---- first loop: compute f_j for j = -1 .. n, store in buf[j+1] ---- */
        mov     $-1, %r11           /* j = -1 */
        xor     %r8, %r8            /* k = j+1 = 0 */

.Lloop1:
        cmp     %rdi, %r11
        jg      .Lloop1_end

        /* compute rowj pointer = q + 56*(j+3) */
        mov     %r11, %rax
        add     $3, %rax            /* m = j+3 */
        imul    $7, %rax, %rax      /* rax = 7*m */
        lea     (%rsi,%rax,8), %rcx /* rcx = rowj */

        movsd   -80(%rcx), %xmm0    /* p_{j-2} */
        movsd   -24(%rcx), %xmm1    /* p_{j-1} */
        movsd    32(%rcx), %xmm2    /* p_j */
        movsd    88(%rcx), %xmm3    /* p_{j+1} */
        movsd   144(%rcx), %xmm4    /* p_{j+2} */
        movsd    40(%rcx), %xmm5    /* gamma_j */
        movsd   -48(%rcx), %xmm6    /* u_{j-1} */
        movsd    64(%rcx), %xmm7    /* u_{j+1} */

        /* Delta p = |p_{j+1} - p_{j-1}| */
        movsd   %xmm3, %xmm8
        subsd   %xmm1, %xmm8
        andpd   abs_mask(%rip), %xmm8

        /* denom = max(eta, |p_{j+2} - p_{j-2}|) */
        movsd   %xmm4, %xmm9
        subsd   %xmm0, %xmm9
        andpd   abs_mask(%rip), %xmm9
        movsd   eta_c(%rip), %xmm10
        maxsd   %xmm10, %xmm9

        /* b = Delta p / denom */
        movsd   %xmm8, %xmm10
        divsd   %xmm9, %xmm10

        /* Z = Delta p / (gamma_j * p_j) */
        movsd   %xmm5, %xmm11
        mulsd   %xmm2, %xmm11
        movsd   %xmm8, %xmm12
        divsd   %xmm11, %xmm12

        /* a = clamp((0.85 - b)/0.10, 0, 1) */
        movsd   c085(%rip), %xmm13
        subsd   %xmm10, %xmm13
        movsd   c010(%rip), %xmm14
        divsd   %xmm14, %xmm13
        movsd   c0(%rip), %xmm14
        maxsd   %xmm14, %xmm13
        movsd   c1(%rip), %xmm14
        minsd   %xmm14, %xmm13          /* xmm13 = a */

        /* condition: u_{j+1} < u_{j-1}  (xmm7 < xmm6) */
        comisd  %xmm6, %xmm7
        jb      .Lcond_true

        /* else branch: f = 1.0 */
        movsd   c1(%rip), %xmm15
        jmp     .Lstore

.Lcond_true:
        movsd   c075(%rip), %xmm14
        subsd   %xmm12, %xmm14
        movsd   c050(%rip), %xmm15
        divsd   %xmm15, %xmm14
        movsd   c0(%rip), %xmm15
        maxsd   %xmm15, %xmm14
        movsd   c1(%rip), %xmm15
        minsd   %xmm15, %xmm14
        maxsd   %xmm13, %xmm14          /* f_cand = max(a, clamp(...)) */
        movsd   %xmm14, %xmm15

.Lstore:
        movsd   %xmm15, (%r9,%r8,8)

        inc     %r11
        inc     %r8
        jmp     .Lloop1

.Lloop1_end:

        /* ---- second loop: flat[i] = min(buf[i], buf[i+1], buf[i+2]) ---- */
        xor     %rax, %rax          /* i = 0 */
.Lloop2:
        cmp     %rdi, %rax
        jge     .Lloop2_end

        movsd   (%r9,%rax,8), %xmm0
        movsd   8(%r9,%rax,8), %xmm1
        minsd   %xmm1, %xmm0
        movsd   16(%r9,%rax,8), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, (%r10,%rax,8)

        inc     %rax
        jmp     .Lloop2
.Lloop2_end:

        mov     %rbp, %rsp
        pop     %rbp
        ret

        .size spark_flattening, .-spark_flattening
