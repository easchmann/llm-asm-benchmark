/* Iterative radix-2 Cooley-Tukey FFT, scalar SSE2.
 * void fft(long n, const double *tw, const double *x, double *y)
 * rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Step 1: copy x into y with bit-reversed indexing.
 * Step 2: in-place butterflies, one stage per len = 2, 4, ..., n.
 *         Stage twiddles are tw[k * (n/len)] for k in [0, len/2).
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

    mov %rdi, %r8           # r8  = n
    mov %rsi, %r9           # r9  = tw
    mov %rdx, %r15          # r15 = x
    mov %rcx, %r10          # r10 = y

    /* ---- bit-reversal copy: y[rev(i)] = x[i] ---- */
    xor %ebx, %ebx          # rbx = j (bit-reversed index)
    xor %r11d, %r11d        # r11 = i
copy_loop:
    cmp %r8, %r11
    jge copy_done
    mov %r11, %rax
    shl $4, %rax
    movups (%r15, %rax), %xmm0
    mov %rbx, %rax
    shl $4, %rax
    movups %xmm0, (%r10, %rax)

    /* advance j to next bit-reversed value */
    mov %r8, %rbp
    shr $1, %rbp            # rbp = k = n/2
next_j:
    test %rbp, %rbp
    jz set_j
    test %rbp, %rbx
    jz set_j
    xor %rbp, %rbx
    shr $1, %rbp
    jmp next_j
set_j:
    or %rbp, %rbx
    inc %r11
    jmp copy_loop
copy_done:

    /* ---- butterfly stages ---- */
    mov $2, %r11            # r11 = len
    mov %r8, %r13
    shr $1, %r13            # r13 = step = n/len (starts at n/2)

stage_loop:
    cmp %r8, %r11
    jg fft_done             # while len <= n
    mov %r11, %r12
    shr $1, %r12            # r12 = half = len/2
    xor %r14d, %r14d        # r14 = s (block start, complex index)

block_loop:
    cmp %r8, %r14
    jge block_done

    xor %r15d, %r15d        # k = 0
    mov %r9, %rbp           # rbp = pw = &tw[0]
    mov %r14, %rax
    shl $4, %rax
    lea (%r10, %rax), %rbx  # rbx = pa = &y[s]

k_loop:
    cmp %r12, %r15
    jge k_done

    mov %r12, %rax
    shl $4, %rax
    lea (%rbx, %rax), %rdi  # rdi = pb = pa + half

    /* load twiddle w = (wr, wi) */
    movsd (%rbp), %xmm2     # wr
    movsd 8(%rbp), %xmm3    # wi

    /* load b = (br, bi) */
    movsd (%rdi), %xmm0     # br
    movsd 8(%rdi), %xmm1    # bi

    /* t = b * w */
    movapd %xmm0, %xmm4
    mulsd %xmm2, %xmm4      # br*wr
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # bi*wi
    subsd %xmm5, %xmm4      # tr = br*wr - bi*wi
    mulsd %xmm3, %xmm0      # br*wi
    mulsd %xmm2, %xmm1      # bi*wr
    addsd %xmm1, %xmm0      # ti = br*wi + bi*wr

    /* load a = (ar, ai) */
    movsd (%rbx), %xmm6
    movsd 8(%rbx), %xmm7

    /* y[s+k] = a + t ; y[s+k+half] = a - t */
    movapd %xmm6, %xmm8
    addsd %xmm4, %xmm8      # ar + tr
    subsd %xmm4, %xmm6      # ar - tr
    movapd %xmm7, %xmm9
    addsd %xmm0, %xmm9      # ai + ti
    subsd %xmm0, %xmm7      # ai - ti

    movsd %xmm8, (%rbx)
    movsd %xmm9, 8(%rbx)
    movsd %xmm6, (%rdi)
    movsd %xmm7, 8(%rdi)

    /* advance */
    add $16, %rbx
    mov %r13, %rax
    shl $4, %rax
    add %rax, %rbp          # pw += 16*step
    inc %r15
    jmp k_loop

k_done:
    add %r11, %r14          # s += len
    jmp block_loop

block_done:
    shl $1, %r11            # len *= 2
    shr $1, %r13            # step /= 2
    jmp stage_loop

fft_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
