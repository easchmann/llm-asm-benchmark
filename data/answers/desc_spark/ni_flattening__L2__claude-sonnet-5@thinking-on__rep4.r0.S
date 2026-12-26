/* call-id: 650099 */
.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
eta_c:
    .double 1e-99
c085_c:
    .double 0.85
c010_c:
    .double 10.0
c075_c:
    .double 0.75
c2_c:
    .double 2.0
one_c:
    .double 1.0

.text
.globl ni_flattening
.type ni_flattening,@function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    push    %rbx

    /* load loop-invariant constants */
    movsd   eta_c(%rip), %xmm8
    movsd   c085_c(%rip), %xmm9
    movsd   c010_c(%rip), %xmm10
    movsd   c075_c(%rip), %xmm11
    movsd   c2_c(%rip), %xmm12
    movsd   one_c(%rip), %xmm13
    pxor    %xmm14, %xmm14          /* zero */
    movapd  abs_mask(%rip), %xmm15  /* abs mask */

    xor     %rax, %rax              /* i = 0 */
    mov     %rdi, %rcx              /* n */
    mov     %rsi, %rbx              /* rbx = base pointer for storage index i (q + 56*i) */

.L_loop:
    cmp     %rcx, %rax
    jge     .L_done

    /* load pressures */
    movsd   32(%rbx), %xmm4         /* p_{i-2} */
    movsd   88(%rbx), %xmm1         /* p_{i-1} */
    movsd   200(%rbx), %xmm2        /* p_{i+1} */
    movsd   256(%rbx), %xmm5        /* p_{i+2} */

    /* dp = |p_{i+1} - p_{i-1}| */
    movsd   %xmm2, %xmm3
    subsd   %xmm1, %xmm3
    andpd   %xmm15, %xmm3           /* xmm3 = dp */

    /* denom = max(eta, |p_{i+2} - p_{i-2}|) */
    subsd   %xmm4, %xmm5
    andpd   %xmm15, %xmm5
    maxsd   %xmm8, %xmm5            /* xmm5 = denom */

    /* b = dp / denom */
    movsd   %xmm3, %xmm6
    divsd   %xmm5, %xmm6            /* xmm6 = b */

    /* Z = dp / (gamma_i * p_i) */
    movsd   152(%rbx), %xmm0        /* gamma_i */
    movsd   144(%rbx), %xmm1        /* p_i */
    mulsd   %xmm1, %xmm0            /* gamma_i * p_i */
    movsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2            /* xmm2 = Z */

    /* a = clamp01((0.85 - b) * 10.0) */
    movsd   %xmm9, %xmm4
    subsd   %xmm6, %xmm4
    mulsd   %xmm10, %xmm4
    maxsd   %xmm14, %xmm4
    minsd   %xmm13, %xmm4           /* xmm4 = a */

    /* s = clamp01((0.75 - Z) * 2.0) */
    movsd   %xmm11, %xmm5
    subsd   %xmm2, %xmm5
    mulsd   %xmm12, %xmm5
    maxsd   %xmm14, %xmm5
    minsd   %xmm13, %xmm5           /* xmm5 = s */

    /* f_temp = max(a, s) */
    maxsd   %xmm5, %xmm4            /* xmm4 = f_temp */

    /* compare u_{i+1} < u_i */
    movsd   120(%rbx), %xmm6        /* u_i */
    movsd   176(%rbx), %xmm7        /* u_{i+1} */
    comisd  %xmm6, %xmm7            /* compare u_{i+1} (dst) to u_i (src) */
    jb      .L_use_f
    movsd   %xmm13, %xmm4           /* flat = 1.0 */
.L_use_f:
    movsd   %xmm4, (%rdx,%rax,8)

    add     $56, %rbx
    inc     %rax
    jmp     .L_loop

.L_done:
    pop     %rbx
    ret

.size ni_flattening, .-ni_flattening
