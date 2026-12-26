    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
#
# Register use (callee-saved, preserved below):
#   rbx = n, r12 = tw, r13 = x, r14 = y, r15 = h (butterfly half-span)
# Scratch:
#   r8  = stride (bit-reversal index i, later twiddle stride n/(2h))
#   r9  = j (bit-reversed index / block start b)
#   r10 = bit mask m / butterfly index k
#   r11 = twiddle index k*stride

fft:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx
    mov %rsi, %r12
    mov %rdx, %r13
    mov %rcx, %r14

    # ---- Bit-reversal permutation: y[rev(i)] = x[i] ----
    xor %r8, %r8            # i = 0
    xor %r9, %r9            # j = 0 (bit-reversed counter)
.Lbr:
    cmp %rbx, %r8
    jge .Lbr_done

    mov %r8, %rax
    shl $4, %rax
    movupd (%r13, %rax), %xmm0      # x[i]

    mov %r9, %rax
    shl $4, %rax
    movupd %xmm0, (%r14, %rax)      # y[j] = x[i]

    # advance j in bit-reversed order
    mov %rbx, %r10
    shr $1, %r10                    # m = n >> 1
.Lrev:
    test %r10, %r10
    jz .Lrev_end
    test %r10, %r9
    jz .Lrev_end
    xor %r10, %r9                   # clear bit m in j
    shr $1, %r10
    jmp .Lrev
.Lrev_end:
    or %r10, %r9                    # set the first clear bit

    inc %r8
    jmp .Lbr
.Lbr_done:

    # ---- Butterfly stages, in place on y ----
    mov $1, %r15                    # h = 1
    mov %rbx, %r8
    shr $1, %r8                     # stride = n / 2 (n/(2h) with h = 1)

.Lstage:
    cmp %rbx, %r15                  # while h < n
    jge .Lstages_done

    xor %r9, %r9                    # b = 0
.Lblock:
    cmp %rbx, %r9                   # while b < n
    jge .Lstage_next

    xor %r10, %r10                  # k = 0
    xor %r11, %r11                  # t = 0 (k * stride)
.Lbfly:
    cmp %r15, %r10                  # while k < h
    jge .Lblock_next

    # rdi = &y[b+k]
    lea (%r9, %r10), %rax
    shl $4, %rax
    add %r14, %rax
    mov %rax, %rdi
    # rsi = &y[b+k+h]
    mov %r15, %rsi
    shl $4, %rsi
    add %rdi, %rsi
    # rdx = &tw[k*stride]
    mov %r11, %rdx
    shl $4, %rdx
    add %r12, %rdx

    # c = y[b+k+h] * w
    movsd (%rsi), %xmm0             # cr
    movsd 8(%rsi), %xmm1            # ci
    movsd (%rdx), %xmm2             # wr
    movsd 8(%rdx), %xmm3            # wi

    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4              # cr*wr
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5              # ci*wi
    subsd %xmm5, %xmm4              # tr = cr*wr - ci*wi

    mulsd %xmm3, %xmm0              # cr*wi
    mulsd %xmm2, %xmm1              # ci*wr
    addsd %xmm1, %xmm0              # ti = cr*wi + ci*wr

    # a = y[b+k]
    movsd (%rdi), %xmm6             # ar
    movsd 8(%rdi), %xmm7            # ai

    # y[b+k]     = a + c
    movsd %xmm6, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, (%rdi)
    movsd %xmm7, %xmm9
    addsd %xmm0, %xmm9
    movsd %xmm9, 8(%rdi)

    # y[b+k+h]   = a - c
    subsd %xmm4, %xmm6
    movsd %xmm6, (%rsi)
    subsd %xmm0, %xmm7
    movsd %xmm7, 8(%rsi)

    inc %r10
    add %r8, %r11
    jmp .Lbfly

.Lblock_next:
    lea (%r9, %r15, 2), %r9         # b += 2h
    jmp .Lblock

.Lstage_next:
    shl $1, %r15                    # h *= 2
    shr $1, %r8                     # stride /= 2
    jmp .Lstage

.Lstages_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
