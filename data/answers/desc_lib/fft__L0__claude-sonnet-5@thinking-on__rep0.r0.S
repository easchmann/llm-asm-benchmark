.text
.globl fft
.type fft, @function
fft:
    push %r12
    push %r13
    push %r14
    push %r15

    /* rdi = n, rsi = tw, rdx = x, rcx = y */

    /* ---- compute bits = ceil(log2(n)) such that (1<<bits) >= n ---- */
    xor %r8, %r8            /* bits = 0 */
    mov $1, %r9              /* val = 1 */
.Lbits_loop:
    cmp %rdi, %r9
    jge .Lbits_done
    add %r9, %r9
    inc %r8
    jmp .Lbits_loop
.Lbits_done:
    /* r8 = bits */

    /* ---- bit-reversal permutation: y[rev(i)] = x[i] ---- */
    xor %r9, %r9              /* i = 0 */
.Lperm_outer:
    cmp %rdi, %r9
    jge .Lperm_done
    mov %r9, %r14               /* working copy of i */
    xor %r10, %r10               /* r = 0 */
    xor %r11, %r11               /* b = 0 */
.Lperm_inner:
    cmp %r8, %r11
    jge .Lperm_inner_done
    mov %r14, %rax
    and $1, %rax
    shr $1, %r14
    shl $1, %r10
    or %rax, %r10
    inc %r11
    jmp .Lperm_inner
.Lperm_inner_done:
    lea (%r9,%r9), %rax
    lea (%rdx,%rax,8), %r15      /* address of x[2*i] */
    lea (%r10,%r10), %rax
    lea (%rcx,%rax,8), %r13      /* address of y[2*r] */
    movsd (%r15), %xmm0
    movsd 8(%r15), %xmm1
    movsd %xmm0, (%r13)
    movsd %xmm1, 8(%r13)
    inc %r9
    jmp .Lperm_outer
.Lperm_done:

    /* ---- iterative FFT ---- */
    mov $2, %r8                 /* len = 2 */
    mov %rdi, %r10
    shr $1, %r10                 /* step = n/2 */
.Llen_loop:
    cmp %rdi, %r8
    jg .Llen_done
    mov %r8, %r9
    shr $1, %r9                   /* half = len/2 */
    xor %r11, %r11                 /* s = 0 */
.Ls_loop:
    cmp %rdi, %r11
    jge .Ls_done
    mov %rsi, %r13                  /* twptr = tw */
    mov %r11, %rax
    shl $4, %rax
    lea (%rcx,%rax), %r14            /* a = y + 16*s */
    mov %r9, %rax
    shl $4, %rax
    lea (%r14,%rax), %r15             /* b = a + 16*half */
    xor %r12, %r12                     /* j = 0 */
.Lj_loop:
    cmp %r9, %r12
    jge .Lj_done
    movsd (%r13), %xmm0           /* wr */
    movsd 8(%r13), %xmm1           /* wi */
    movsd (%r15), %xmm2            /* b0 */
    movsd 8(%r15), %xmm3            /* b1 */
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4               /* wr*b0 */
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5                /* wi*b1 */
    subsd %xmm5, %xmm4                 /* tr = wr*b0 - wi*b1 */
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5                  /* wr*b1 */
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6                   /* wi*b0 */
    addsd %xmm6, %xmm5                    /* ti = wr*b1 + wi*b0 */
    movsd (%r14), %xmm6               /* a0 */
    movsd 8(%r14), %xmm7                /* a1 */
    movsd %xmm6, %xmm0
    subsd %xmm4, %xmm0                   /* new_b0 = a0 - tr */
    movsd %xmm0, (%r15)
    movsd %xmm7, %xmm1
    subsd %xmm5, %xmm1                    /* new_b1 = a1 - ti */
    movsd %xmm1, 8(%r15)
    addsd %xmm4, %xmm6                     /* new_a0 = a0 + tr */
    movsd %xmm6, (%r14)
    addsd %xmm5, %xmm7                      /* new_a1 = a1 + ti */
    movsd %xmm7, 8(%r14)

    add $16, %r14
    add $16, %r15
    mov %r10, %rax
    shl $4, %rax
    add %rax, %r13
    inc %r12
    jmp .Lj_loop
.Lj_done:
    add %r8, %r11
    jmp .Ls_loop
.Ls_done:
    shl $1, %r8
    shr $1, %r10
    jmp .Llen_loop
.Llen_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    .size fft, .-fft
