# x86-64 AT&T syntax, SysV ABI
# void fft(long n, const double *tw, const double *x, double *y)
#
# Iterative radix-2 Cooley-Tukey FFT (decimation in time).
# Step 1: bit-reversal permutation copy x -> y.
# Step 2: log2(n) butterfly stages combining adjacent sub-transforms,
#         using twiddle factors directly from tw (tw[m] = omega_n^m).

.globl fft
.type fft, @function
fft:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15      # n
    mov %rsi, %r14      # tw
    mov %rdx, %r13      # x
    mov %rcx, %r12      # y

    bsf %r15, %r11      # k = log2(n)

    # ---- Phase 1: bit-reversal permutation copy x -> y ----
    xor %rax, %rax          # j = 0
.Lbitrev_loop:
    cmp %r15, %rax
    jge .Lbitrev_done

    mov %rax, %rcx           # tmp = j
    xor %rdx, %rdx            # r = 0
    mov %r11, %r8               # i = k
.Lrev_inner:
    test %r8, %r8
    jz .Lrev_inner_done
    mov %rcx, %r9
    and $1, %r9
    shl $1, %rdx
    or %r9, %rdx
    shr $1, %rcx
    dec %r8
    jmp .Lrev_inner
.Lrev_inner_done:
    mov %rax, %r9
    shl $4, %r9
    add %r13, %r9              # address of x[j]
    mov %rdx, %r10
    shl $4, %r10
    add %r12, %r10              # address of y[r]
    movupd (%r9), %xmm0
    movupd %xmm0, (%r10)

    inc %rax
    jmp .Lbitrev_loop
.Lbitrev_done:

    # ---- Phase 2: iterative butterfly stages ----
    mov $1, %rcx            # s = 1
.Lstage_loop:
    cmp %r11, %rcx
    jg .Lstages_done

    mov $1, %rsi
    shl %cl, %rsi             # m = 1 << s
    mov %rsi, %rdi
    shr $1, %rdi                # half = m / 2

    mov %r15, %r8
    shr %cl, %r8                  # stride = n >> s

    xor %r9, %r9                   # k0 = 0
.Lblock_loop:
    cmp %r15, %r9
    jge .Lstage_next

    xor %r10, %r10                   # j = 0
.Linner_loop:
    cmp %rdi, %r10
    jge .Lblock_next

    # idx = j * stride ; load twiddle tw[idx]
    mov %r10, %rax
    imul %r8, %rax
    shl $4, %rax
    movsd (%r14,%rax), %xmm0        # wr
    movsd 8(%r14,%rax), %xmm1       # wi

    # load u = y[k0+j]
    mov %r9, %rdx
    add %r10, %rdx
    shl $4, %rdx                     # ou = (k0+j)*16
    movsd (%r12,%rdx), %xmm2         # ur
    movsd 8(%r12,%rdx), %xmm3        # ui

    # load v = y[k0+j+half]
    mov %rdi, %rax
    shl $4, %rax                       # half*16
    mov %rdx, %r13
    add %rax, %r13                      # ov = ou + half*16
    movsd (%r12,%r13), %xmm4           # vr
    movsd 8(%r12,%r13), %xmm5          # vi

    # t = v * w
    movsd %xmm4, %xmm6
    mulsd %xmm0, %xmm6                  # vr*wr
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7                  # vi*wi
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8                  # tr = vr*wr - vi*wi

    movsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9                  # vr*wi
    movsd %xmm5, %xmm10
    mulsd %xmm0, %xmm10                 # vi*wr
    movsd %xmm9, %xmm11
    addsd %xmm10, %xmm11                # ti = vr*wi + vi*wr

    movsd %xmm2, %xmm12
    addsd %xmm8, %xmm12                  # ur+tr
    movsd %xmm3, %xmm13
    addsd %xmm11, %xmm13                 # ui+ti
    movsd %xmm2, %xmm14
    subsd %xmm8, %xmm14                  # ur-tr
    movsd %xmm3, %xmm15
    subsd %xmm11, %xmm15                 # ui-ti

    movsd %xmm12, (%r12,%rdx)
    movsd %xmm13, 8(%r12,%rdx)
    movsd %xmm14, (%r12,%r13)
    movsd %xmm15, 8(%r12,%r13)

    inc %r10
    jmp .Linner_loop

.Lblock_next:
    add %rsi, %r9
    jmp .Lblock_loop

.Lstage_next:
    inc %rcx
    jmp .Lstage_loop

.Lstages_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size fft, .-fft
