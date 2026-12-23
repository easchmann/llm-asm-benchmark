    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
#
# Register use after setup:
#   r12 = n, r13 = tw, r15 = y
#   rbx = bits (phase 1), then step (phase 2)
#   rbp = len, r14 = half, r8 = s, r9 = j
fft:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12              # n
    mov %rsi, %r13              # tw
    mov %rdx, %r14              # x
    mov %rcx, %r15              # y

    # bits = smallest value with (1 << bits) >= n
    xor %ebx, %ebx
.Lbits:
    mov %rbx, %rcx
    mov $1, %eax
    shl %cl, %rax
    cmp %r12, %rax
    jge .Lbits_done
    inc %rbx
    jmp .Lbits
.Lbits_done:

    # Bit-reversal permutation: y[rev(i)] = x[i]
    xor %r8d, %r8d              # i = 0
.Lperm:
    cmp %r12, %r8
    jge .Lperm_done
    xor %r9d, %r9d              # r = 0
    mov %r8, %r10               # t = i
    xor %r11d, %r11d            # b = 0
.Lrev:
    cmp %rbx, %r11
    jge .Lrev_done
    mov %r10, %rax
    and $1, %rax                # bit = t & 1
    lea (%rax,%r9,2), %r9       # r = 2*r + bit
    shr $1, %r10                # t >>= 1
    inc %r11
    jmp .Lrev
.Lrev_done:
    mov %r8, %rax
    shl $4, %rax
    movups (%r14,%rax), %xmm0   # x[i] (re, im)
    mov %r9, %rax
    shl $4, %rax
    movups %xmm0, (%r15,%rax)   # y[r] = x[i]
    inc %r8
    jmp .Lperm
.Lperm_done:

    # Butterfly stages
    mov %r12, %rbx
    shr $1, %rbx                # step = n / 2 (for len = 2)
    mov $2, %rbp                # len = 2
.Llen:
    cmp %r12, %rbp
    jg .Ldone
    mov %rbp, %r14
    shr $1, %r14                # half = len / 2
    xor %r8d, %r8d              # s = 0
.Ls:
    cmp %r12, %r8
    jge .Lsnext
    xor %r9d, %r9d              # j = 0
.Lj:
    cmp %r14, %r9
    jge .Ljnext

    # twiddle w = tw[j*step]
    mov %r9, %rax
    imul %rbx, %rax
    shl $4, %rax
    movsd (%r13,%rax), %xmm0    # wr
    movsd 8(%r13,%rax), %xmm1   # wi

    # a = y + 16*(s+j), b = y + 16*(s+j+half)
    lea (%r8,%r9), %rax
    shl $4, %rax
    lea (%r15,%rax), %rdx       # a
    lea (%r8,%r9), %rax
    add %r14, %rax
    shl $4, %rax
    lea (%r15,%rax), %rcx       # b

    movsd (%rcx), %xmm2         # b0
    movsd 8(%rcx), %xmm3        # b1

    # tr = wr*b0 - wi*b1
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4          # wr*b0
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5          # wi*b1
    subsd %xmm5, %xmm4          # xmm4 = tr

    # ti = wr*b1 + wi*b0
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5          # wr*b1
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6          # wi*b0
    addsd %xmm6, %xmm5          # xmm5 = ti

    movsd (%rdx), %xmm7         # a0
    movsd 8(%rdx), %xmm8        # a1

    # b[0] = a0 - tr, b[1] = a1 - ti
    movsd %xmm7, %xmm9
    subsd %xmm4, %xmm9
    movsd %xmm8, %xmm10
    subsd %xmm5, %xmm10
    movsd %xmm9, (%rcx)
    movsd %xmm10, 8(%rcx)

    # a[0] = a0 + tr, a[1] = a1 + ti
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm8
    movsd %xmm7, (%rdx)
    movsd %xmm8, 8(%rdx)

    inc %r9
    jmp .Lj
.Ljnext:
    add %rbp, %r8              # s += len
    jmp .Ls
.Lsnext:
    shl $1, %rbp               # len *= 2
    shr $1, %rbx               # step /= 2
    jmp .Llen

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
