/* fft.S - x86-64 AT&T syntax implementation of fft()
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Arguments (SysV):
 *   rdi = n
 *   rsi = tw
 *   rdx = x
 *   rcx = y
 */

    .text
    .globl fft
    .type fft, @function

fft:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp        /* keep 16-byte alignment (6 pushes + 8) */

    mov %rdi, %r15      /* n */
    mov %rsi, %r14      /* tw */
    mov %rdx, %r13      /* x */
    mov %rcx, %r12      /* y */

    /* compute bits: smallest bits with (1<<bits) >= n */
    xor %rbx, %rbx      /* bits = 0 */
    mov $1, %rax
bits_loop:
    cmp %r15, %rax
    jge bits_done
    shl $1, %rax
    inc %rbx
    jmp bits_loop
bits_done:
    /* rbx = bits */

    /* bit-reversal permutation copy from x to y */
    xor %r8, %r8        /* i = 0 */
perm_loop:
    cmp %r15, %r8
    jge perm_done

    xor %r9, %r9        /* r = 0 */
    xor %r10, %r10      /* b = 0 */
perm_bit_loop:
    cmp %rbx, %r10
    jge perm_bit_done
    mov %r8, %r11
    mov %r10, %rcx
    shr %cl, %r11
    and $1, %r11
    mov %rbx, %rax
    dec %rax
    sub %r10, %rax          /* rax = bits-1-b */
    mov %rax, %rcx
    shl %cl, %r11
    or %r11, %r9
    inc %r10
    jmp perm_bit_loop
perm_bit_done:
    /* y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]; i.e. 16 bytes copy */
    lea (%r13,%r8,8), %rax
    lea (%rax,%r8,8), %rax    /* x + i*16 */
    lea (%r12,%r9,8), %rdx
    lea (%rdx,%r9,8), %rdx    /* y + r*16 */
    movupd (%rax), %xmm0
    movupd %xmm0, (%rdx)

    inc %r8
    jmp perm_loop
perm_done:

    /* FFT stages */
    cmp $1, %r15
    jle fft_end

    mov $2, %r8          /* len = 2 */
stage_loop:
    cmp %r15, %r8
    jg stage_done

    mov %r8, %r9
    shr $1, %r9          /* half = len/2 */

    mov %r15, %rax
    xor %rdx, %rdx
    div %r8              /* rax = step = n/len */
    mov %rax, %r11        /* step */

    xor %rbp, %rbp        /* s = 0 */
s_loop:
    cmp %r15, %rbp
    jge s_done

    xor %rcx, %rcx         /* j = 0 */
j_loop:
    cmp %r9, %rcx
    jge j_done

    /* tw index: 2*j*step complex-offset -> byte offset = (j*step)*16 */
    mov %rcx, %rax
    imul %r11, %rax        /* j*step */
    lea (%r14,%rax,8), %rsi
    lea (%rsi,%rax,8), %rsi
    movsd (%rsi), %xmm0      /* wr */
    movsd 8(%rsi), %xmm1     /* wi */

    /* a index = s+j, b index = s+j+half (complex indices) */
    lea (%rbp,%rcx), %rax     /* s+j */
    lea (%rax,%r9), %rdx      /* s+j+half */

    mov %rax, %rdi
    shl $4, %rdi
    add %r12, %rdi            /* rdi = addr_a */
    mov %rdx, %rsi
    shl $4, %rsi
    add %r12, %rsi            /* rsi = addr_b */

    movsd (%rsi), %xmm2        /* b0 */
    movsd 8(%rsi), %xmm3       /* b1 */

    movapd %xmm0, %xmm4
    mulsd %xmm2, %xmm4          /* wr*b0 */
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5          /* wi*b1 */
    subsd %xmm5, %xmm4          /* tr = wr*b0 - wi*b1 */

    movapd %xmm0, %xmm6
    mulsd %xmm3, %xmm6          /* wr*b1 */
    movapd %xmm1, %xmm7
    mulsd %xmm2, %xmm7          /* wi*b0 */
    addsd %xmm7, %xmm6          /* ti = wr*b1 + wi*b0 */

    movsd (%rdi), %xmm8
    movsd 8(%rdi), %xmm9        /* a0, a1 */

    movapd %xmm8, %xmm10
    subsd %xmm4, %xmm10         /* a0 - tr */
    movapd %xmm9, %xmm11
    subsd %xmm6, %xmm11         /* a1 - ti */
    movsd %xmm10, (%rsi)
    movsd %xmm11, 8(%rsi)

    addsd %xmm4, %xmm8          /* a0 + tr */
    addsd %xmm6, %xmm9          /* a1 + ti */
    movsd %xmm8, (%rdi)
    movsd %xmm9, 8(%rdi)

    inc %rcx
    jmp j_loop
j_done:
    add %r8, %rbp
    jmp s_loop
s_done:
    shl $1, %r8
    jmp stage_loop
stage_done:
fft_end:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size fft, .-fft
