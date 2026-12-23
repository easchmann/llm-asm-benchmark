# void fft(long n, const double *tw, const double *x, double *y)
#
# Iterative radix-2 decimation-in-time FFT, out of place.
#   1. Copy x into y in bit-reversed index order.
#   2. For len = 2, 4, ..., n, apply butterflies in place on y using
#      twiddles tw[k * (n/len)] for k in [0, len/2).
# Uses scalar SSE2 double-precision arithmetic only. No calls are made.
#
# Register usage:
#   r8  = n            r9  = tw           r10 = x (bit-reversal), then half*16
#   r11 = y            r12 = len          r13 = half
#   r14 = step         r15 = start        rbx = k / j
#   rbp = tw index     rsi/rdi = byte offsets of a and b
#   rax, rdx = scratch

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

    mov %rdi, %r8                 # n
    mov %rsi, %r9                 # tw
    mov %rdx, %r10                # x
    mov %rcx, %r11                # y

    # ---- Bit-reversal permutation: y[rev(i)] = x[i] ----
    xor %eax, %eax                # i = 0
    xor %ebx, %ebx                # j = rev(i), starts at 0
.Lbr:
    cmp %r8, %rax
    jge .Lbr_done

    mov %rax, %r12
    shl $4, %r12                  # byte offset of x[i]
    mov %rbx, %r13
    shl $4, %r13                  # byte offset of y[j]
    movupd (%r10,%r12), %xmm0
    movupd %xmm0, (%r11,%r13)

    # next bit-reversed j: m = n>>1; while (j & m) { j ^= m; m >>= 1; } j |= m
    mov %r8, %rbp
    shr $1, %rbp
.Lnext:
    test %rbp, %rbp
    jz .Lnext_done
    mov %rbx, %r14
    and %rbp, %r14
    jz .Lnext_done
    xor %rbp, %rbx
    shr $1, %rbp
    jmp .Lnext
.Lnext_done:
    or %rbp, %rbx

    inc %rax
    jmp .Lbr
.Lbr_done:

    # ---- Butterfly stages ----
    mov $2, %r12                  # len = 2
.Lstage:
    cmp %r8, %r12
    jg .Ldone                     # while len <= n

    mov %r12, %r13
    shr $1, %r13                  # half = len / 2

    mov %r13, %r10
    shl $4, %r10                  # half in bytes (x is no longer needed)

    mov %r8, %rax
    xor %edx, %edx
    div %r12                      # rax = n / len
    mov %rax, %r14                # step = n / len

    xor %r15d, %r15d              # start = 0
.Lstart:
    cmp %r8, %r15
    jge .Lstage_next

    xor %ebx, %ebx                # k = 0
    xor %ebp, %ebp                # twiddle index = 0
.Lk:
    cmp %r13, %rbx
    jge .Lstart_next

    mov %r15, %rsi
    add %rbx, %rsi
    shl $4, %rsi                  # byte offset of a = start + k
    lea (%rsi,%r10), %rdi         # byte offset of b = a + half

    mov %rbp, %rdx
    shl $4, %rdx                  # byte offset of twiddle
    movsd (%r9,%rdx), %xmm8       # wr
    movsd 8(%r9,%rdx), %xmm9      # wi

    movsd (%r11,%rdi), %xmm10     # br
    movsd 8(%r11,%rdi), %xmm11    # bi
    movsd (%r11,%rsi), %xmm0      # ar
    movsd 8(%r11,%rsi), %xmm1     # ai

    # v = b * w
    movapd %xmm10, %xmm2
    mulsd %xmm8, %xmm2            # br*wr
    movapd %xmm11, %xmm3
    mulsd %xmm9, %xmm3            # bi*wi
    subsd %xmm3, %xmm2            # vr = br*wr - bi*wi

    mulsd %xmm9, %xmm10           # br*wi
    mulsd %xmm8, %xmm11           # bi*wr
    addsd %xmm11, %xmm10          # vi = br*wi + bi*wr

    # a' = a + v ; b' = a - v
    movapd %xmm0, %xmm4
    addsd %xmm2, %xmm4            # ar + vr
    movapd %xmm1, %xmm5
    addsd %xmm10, %xmm5           # ai + vi
    subsd %xmm2, %xmm0           # ar - vr
    subsd %xmm10, %xmm1          # ai - vi

    movsd %xmm4, (%r11,%rsi)
    movsd %xmm5, 8(%r11,%rsi)
    movsd %xmm0, (%r11,%rdi)
    movsd %xmm1, 8(%r11,%rdi)

    inc %rbx
    add %r14, %rbp                # twiddle index += step
    jmp .Lk

.Lstart_next:
    add %r12, %r15                # start += len
    jmp .Lstart

.Lstage_next:
    shl $1, %r12                  # len *= 2
    jmp .Lstage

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
