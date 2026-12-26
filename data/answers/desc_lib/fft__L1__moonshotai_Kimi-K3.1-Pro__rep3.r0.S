        .text
        .p2align 4
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n */
        movq    %rsi, %r13              /* r13 = tw */
        movq    %rdx, %r14              /* r14 = x */
        movq    %rcx, %r15              /* r15 = y */

        cmpq    $1, %r12
        jne     .Lgeneral_case

        /* For n == 1, w(0) = 1 and tw is empty. */
        movupd  (%r14), %xmm0
        movupd  %xmm0, (%r15)
        jmp     .Ldone

.Lgeneral_case:
        movq    %r12, %rbp
        shrq    $1, %rbp                /* rbp = n / 2 */
        xorl    %ebx, %ebx              /* rbx = k */
        movq    %r15, %rdi              /* output complex-number pointer */

.Louter_loop:
        pxor    %xmm0, %xmm0            /* accumulator: [real, imag] */
        movq    %r14, %r10              /* current x element */
        xorl    %r8d, %r8d              /* r8 = j */
        xorl    %r9d, %r9d              /* r9 = m = j*k mod n */

.Linner_loop:
        /* Load w(m), using tw[m-n/2] and negation in the upper half. */
        cmpq    %rbp, %r9
        jae     .Lupper_half

        movq    %r9, %rax
        shlq    $4, %rax                /* complex numbers are 16 bytes */
        movupd  (%r13,%rax), %xmm2
        jmp     .Ltwiddle_ready

.Lupper_half:
        movq    %r9, %rax
        subq    %rbp, %rax
        shlq    $4, %rax
        movupd  (%r13,%rax), %xmm2
        xorpd   .Lnegate_both(%rip), %xmm2

.Ltwiddle_ready:
        /*
         * xmm1 = [xr, xi], xmm2 = [wr, wi].
         * Form [xr*wr - xi*wi, xr*wi + xi*wr].
         */
        movupd  (%r10), %xmm1

        movapd  %xmm1, %xmm3
        shufpd  $0, %xmm3, %xmm3        /* [xr, xr] */
        mulpd   %xmm2, %xmm3            /* [xr*wr, xr*wi] */

        movapd  %xmm1, %xmm4
        shufpd  $3, %xmm4, %xmm4        /* [xi, xi] */
        movapd  %xmm2, %xmm5
        shufpd  $1, %xmm5, %xmm5        /* [wi, wr] */
        mulpd   %xmm5, %xmm4            /* [xi*wi, xi*wr] */
        xorpd   .Lnegate_low(%rip), %xmm4
        addpd   %xmm4, %xmm3
        addpd   %xmm3, %xmm0

        addq    $16, %r10

        /* Advance m from j*k mod n to (j+1)*k mod n without division. */
        addq    %rbx, %r9
        cmpq    %r12, %r9
        jb      .Lno_wrap
        subq    %r12, %r9
.Lno_wrap:
        incq    %r8
        cmpq    %r12, %r8
        jb      .Linner_loop

        movupd  %xmm0, (%rdi)
        addq    $16, %rdi
        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Louter_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   fft, .-fft

        .section .rodata
        .p2align 4
.Lnegate_both:
        .quad   0x8000000000000000
        .quad   0x8000000000000000
.Lnegate_low:
        .quad   0x8000000000000000
        .quad   0

        .section .note.GNU-stack,"",@progbits
