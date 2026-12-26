# void fft(long n, const double *tw, const double *x, double *y)
#
# Iterative radix-2 decimation-in-time FFT.
#
# Layout: x, y hold n complex numbers interleaved (re,im), 2*n doubles each.
# tw holds n/2 complex numbers (e^{-2*pi*i*m/n} for m = 0 .. n/2-1).
#
# Step 1: bit-reversal permutation copy x -> y.
# Step 2: standard butterfly stages, using tw[j*stride] (stride = n/len)
#         as the twiddle factor e^{-2*pi*i*j/len} for stage size "len".

.text
.globl fft
.type fft, @function
fft:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # n
    mov %rsi, %r13      # tw
    mov %rdx, %r14       # x
    mov %rcx, %r15       # y

    bsr %r12, %rbx       # L = log2(n)   (n >= 1, power of two)

    # ---------- bit-reversal copy: y[rev(i)] = x[i] ----------
    xor %r8, %r8          # i = 0
.Lbr_loop:
    cmp %r12, %r8
    jge .Lbr_done
    xor %r9, %r9           # rev = 0
    mov %r8, %r10           # t = i
    mov %rbx, %r11           # b = L
.Lbr_inner:
    test %r11, %r11
    jz .Lbr_inner_done
    shl $1, %r9
    mov %r10, %rax
    and $1, %rax
    or %rax, %r9
    shr $1, %r10
    dec %r11
    jmp .Lbr_inner
.Lbr_inner_done:
    mov %r8, %rax
    shl $4, %rax             # byte offset of x[i]
    mov %r9, %rcx
    shl $4, %rcx             # byte offset of y[rev]
    movupd (%r14,%rax), %xmm0
    movupd %xmm0, (%r15,%rcx)
    inc %r8
    jmp .Lbr_loop
.Lbr_done:

    cmp $1, %r12
    jle .Lret

    mov $1, %r8               # lvl = 1
.Lstage_loop:
    cmp %rbx, %r8
    jg .Lret

    mov %r8, %rcx
    mov $1, %r9
    shl %cl, %r9               # len = 1 << lvl
    mov %r9, %r10
    shr $1, %r10               # half = len / 2
    mov %r12, %r11
    mov %r8, %rcx
    shr %cl, %r11               # stride = n >> lvl  (== n/len)

    xor %rax, %rax                # i = 0 (block start)
.Lblock_loop:
    cmp %r12, %rax
    jge .Lstage_next
    xor %rdx, %rdx                 # j = 0
.Linner_loop:
    cmp %r10, %rdx
    jge .Lblock_next

    lea (%rax,%rdx), %rsi            # idx1 = i + j
    lea (%rsi,%r10), %rdi             # idx2 = idx1 + half

    mov %rdx, %rcx
    imul %r11, %rcx                    # twidx = j * stride

    shl $4, %rsi                        # byte offset of y[idx1]
    shl $4, %rdi                        # byte offset of y[idx2]
    shl $4, %rcx                        # byte offset of tw[twidx]

    movsd   (%r15,%rsi), %xmm0          # u_re
    movsd  8(%r15,%rsi), %xmm1          # u_im
    movsd   (%r15,%rdi), %xmm2          # a = v_re
    movsd  8(%r15,%rdi), %xmm3          # b = v_im
    movsd   (%r13,%rcx), %xmm4          # c = w_re
    movsd  8(%r13,%rcx), %xmm5          # d = w_im

    movapd %xmm2, %xmm6
    mulsd  %xmm4, %xmm6                  # a*c
    movapd %xmm3, %xmm7
    mulsd  %xmm5, %xmm7                  # b*d
    subsd  %xmm7, %xmm6                  # t_re = a*c - b*d

    movapd %xmm2, %xmm8
    mulsd  %xmm5, %xmm8                  # a*d
    movapd %xmm3, %xmm9
    mulsd  %xmm4, %xmm9                  # b*c
    addsd  %xmm9, %xmm8                  # t_im = a*d + b*c

    movapd %xmm0, %xmm10
    addsd  %xmm6, %xmm10                 # re1 = u_re + t_re
    movapd %xmm1, %xmm11
    addsd  %xmm8, %xmm11                 # im1 = u_im + t_im

    movapd %xmm0, %xmm12
    subsd  %xmm6, %xmm12                 # re2 = u_re - t_re
    movapd %xmm1, %xmm13
    subsd  %xmm8, %xmm13                 # im2 = u_im - t_im

    movsd %xmm10, (%r15,%rsi)
    movsd %xmm11, 8(%r15,%rsi)
    movsd %xmm12, (%r15,%rdi)
    movsd %xmm13, 8(%r15,%rdi)

    inc %rdx
    jmp .Linner_loop
.Lblock_next:
    mov %r10, %rcx
    shl $1, %rcx                # len = half*2
    add %rcx, %rax                # i += len
    jmp .Lblock_loop
.Lstage_next:
    inc %r8
    jmp .Lstage_loop

.Lret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size fft, .-fft
