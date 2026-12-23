# x86-64 AT&T syntax, SysV calling convention
# void fft(long n, const double *tw, const double *x, double *y)
#
# Iterative radix-2 Cooley-Tukey DIT FFT:
#   1) bit-reversal permutation copy of x into y
#   2) in-place butterfly stages using the supplied twiddle table tw,
#      where at stage with sub-size m, half=m/2, the twiddle used for
#      butterfly index j (0<=j<half) is tw[j*(n/m)], matching
#      tw[m] = e^{-2*pi*i*m/n}.

.globl fft
.text
fft:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8          # n
    mov %rsi, %r9          # tw
    mov %rdx, %r10         # x
    mov %rcx, %r11         # y

    bsf %r8, %rax
    mov %rax, %r12          # k = log2(n)

    # ---------------- bit-reversal copy x -> y ----------------
    xor %r13, %r13           # j = 0
.Lbrev_loop:
    cmp %r8, %r13
    jge .Lbrev_done

    mov %r13, %rax           # tmp = j
    xor %r14, %r14           # rev = 0
    mov %r12, %r15           # bitcount = k
.Lbrev_bits:
    test %r15, %r15
    jz .Lbrev_bits_done
    mov %rax, %rdx
    and $1, %rdx
    shl $1, %r14
    or  %rdx, %r14
    shr $1, %rax
    dec %r15
    jmp .Lbrev_bits
.Lbrev_bits_done:

    mov %r13, %rax
    shl $4, %rax
    add %r10, %rax           # addr_x = x + j*16

    mov %r14, %rdx
    shl $4, %rdx
    add %r11, %rdx           # addr_y = y + rev*16

    movupd (%rax), %xmm0
    movupd %xmm0, (%rdx)

    inc %r13
    jmp .Lbrev_loop
.Lbrev_done:

    test %r12, %r12
    jz .Lfft_ret

    # ---------------- iterative butterfly stages ----------------
    mov $1, %r13              # s = 1
.Lstage_loop:
    cmp %r12, %r13
    jg .Lfft_ret

    mov $1, %r14
    mov %r13, %rcx
    shl %cl, %r14              # m = 1 << s
    mov %r14, %r15
    shr $1, %r15                # half = m / 2

    mov %r8, %rbx
    mov %r13, %rcx
    shr %cl, %rbx                # strideTw = n >> s  (== n/m)

    xor %rax, %rax               # i = 0 (block start)
.Lblock_loop:
    cmp %r8, %rax
    jge .Lstage_next

    xor %rcx, %rcx                # j = 0
.Linner_loop:
    cmp %r15, %rcx
    jge .Lblock_next

    mov %rcx, %rdx
    imul %rbx, %rdx                # idx = j * strideTw

    mov %rdx, %rsi
    shl $4, %rsi
    add %r9, %rsi                   # tw address = tw + idx*16

    movsd (%rsi), %xmm0             # wr
    movsd 8(%rsi), %xmm1            # wi

    mov %rax, %rdi
    add %rcx, %rdi                  # posU = i + j

    mov %rdi, %rsi
    shl $4, %rsi
    add %r11, %rsi                   # addr_u = y + posU*16

    mov %r15, %rdx
    shl $4, %rdx
    add %rsi, %rdx                    # addr_v = addr_u + half*16

    movsd (%rsi), %xmm2               # ur
    movsd 8(%rsi), %xmm3              # ui
    movsd (%rdx), %xmm4               # vr
    movsd 8(%rdx), %xmm5              # vi

    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6                 # wr*vr
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7                 # wi*vi
    subsd %xmm7, %xmm6                 # t_r = wr*vr - wi*vi

    movsd %xmm0, %xmm8
    mulsd %xmm5, %xmm8                  # wr*vi
    movsd %xmm1, %xmm9
    mulsd %xmm4, %xmm9                  # wi*vr
    addsd %xmm9, %xmm8                  # t_i = wr*vi + wi*vr

    movsd %xmm2, %xmm10
    addsd %xmm6, %xmm10                  # ur + t_r
    movsd %xmm10, (%rsi)

    movsd %xmm3, %xmm11
    addsd %xmm8, %xmm11                  # ui + t_i
    movsd %xmm11, 8(%rsi)

    movsd %xmm2, %xmm12
    subsd %xmm6, %xmm12                  # ur - t_r
    movsd %xmm12, (%rdx)

    movsd %xmm3, %xmm13
    subsd %xmm8, %xmm13                  # ui - t_i
    movsd %xmm13, 8(%rdx)

    inc %rcx
    jmp .Linner_loop

.Lblock_next:
    add %r14, %rax                 # i += m
    jmp .Lblock_loop

.Lstage_next:
    inc %r13
    jmp .Lstage_loop

.Lfft_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
