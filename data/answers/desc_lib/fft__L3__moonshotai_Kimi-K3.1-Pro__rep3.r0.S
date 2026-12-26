    .text
    .globl  fft
    .type   fft, @function
fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve the arguments in callee-saved registers. */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* tw */
    movq    %rdx, %r14          /* x */
    movq    %rcx, %r15          /* y */

    /*
     * Copy x to y in bit-reversed order.
     *
     * rbx = ordinary counter j
     * rbp = bit-reversed counter
     */
    xorl    %ebx, %ebx
    xorl    %ebp, %ebp

.Lcopy:
    movq    %rbx, %rax
    shlq    $4, %rax            /* 16 bytes per complex number */
    movdqu  (%r14,%rax), %xmm0

    movq    %rbp, %rax
    shlq    $4, %rax
    movdqu  %xmm0, (%r15,%rax)

    /* Increment the bit-reversed counter. */
    movq    %r12, %rax
    shrq    $1, %rax

.Lreverse_increment:
    testq   %rax, %rbp
    jz      .Lreverse_flip
    xorq    %rax, %rbp
    shrq    $1, %rax
    jmp     .Lreverse_increment

.Lreverse_flip:
    xorq    %rax, %rbp
    incq    %rbx
    cmpq    %r12, %rbx
    jb      .Lcopy

    cmpq    $1, %r12
    je      .Ldone

    /* r14 = one byte past the end of y. */
    movq    %r12, %r14
    shlq    $4, %r14
    addq    %r15, %r14

    /*
     * Iterative radix-2 decimation-in-time butterflies.
     *
     * rbx = current transform length, initially 2
     * rbp = twiddle-index stride n/length, initially n/2
     */
    movq    $2, %rbx
    movq    %r12, %rbp
    shrq    $1, %rbp

.Lstage:
    movq    %rbx, %r8
    shrq    $1, %r8             /* r8 = half the transform length */

    movq    %rbx, %r9
    shlq    $4, %r9             /* bytes between consecutive groups */

    movq    %rbp, %r10
    shlq    $4, %r10            /* bytes between successive twiddles */

    movq    %r15, %r11          /* start of current group */

.Lgroup:
    movq    %r11, %rsi          /* pointer to u = y[base+m] */

    movq    %r8, %rax
    shlq    $4, %rax
    leaq    (%r11,%rax), %rdi   /* pointer to v = y[base+m+half] */

    movq    %r13, %rdx          /* twiddle pointer */
    movq    %r8, %rcx           /* butterfly count */

.Lbutterfly:
    /* Load u, v, and w. */
    movsd   0(%rsi), %xmm0      /* u.real */
    movsd   8(%rsi), %xmm1      /* u.imag */
    movsd   0(%rdi), %xmm2      /* v.real */
    movsd   8(%rdi), %xmm3      /* v.imag */
    movsd   0(%rdx), %xmm4      /* w.real */
    movsd   8(%rdx), %xmm5      /* w.imag */

    /* xmm6:xmm7 = v * w. */
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6        /* v.real * w.real */
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7        /* v.imag * w.imag */
    subsd   %xmm7, %xmm6        /* product.real */

    movapd  %xmm2, %xmm7
    mulsd   %xmm5, %xmm7        /* v.real * w.imag */
    movapd  %xmm3, %xmm8
    mulsd   %xmm4, %xmm8        /* v.imag * w.real */
    addsd   %xmm8, %xmm7        /* product.imag */

    /* First output: u + v*w. */
    movapd  %xmm0, %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm8, 0(%rsi)

    movapd  %xmm1, %xmm9
    addsd   %xmm7, %xmm9
    movsd   %xmm9, 8(%rsi)

    /* Second output: u - v*w. */
    subsd   %xmm6, %xmm0
    subsd   %xmm7, %xmm1
    movsd   %xmm0, 0(%rdi)
    movsd   %xmm1, 8(%rdi)

    addq    $16, %rsi
    addq    $16, %rdi
    addq    %r10, %rdx

    decq    %rcx
    jnz     .Lbutterfly

    addq    %r9, %r11
    cmpq    %r14, %r11
    jb      .Lgroup

    /* Advance to the next transform length. */
    shrq    $1, %rbp
    addq    %rbx, %rbx
    cmpq    %r12, %rbx
    jbe     .Lstage

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
