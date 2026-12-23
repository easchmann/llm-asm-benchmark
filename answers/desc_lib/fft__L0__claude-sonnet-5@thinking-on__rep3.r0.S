# x86-64 AT&T assembly implementation of:
# void fft(long n, const double *tw, const double *x, double *y)
#
# SysV calling convention: n -> rdi, tw -> rsi, x -> rdx, y -> rcx

    .text
    .globl fft
    .type fft, @function
fft:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r12        # n
    movq %rsi, %r13        # tw
    movq %rdx, %r14        # x
    movq %rcx, %r15        # y

    # ---- compute bits: smallest b such that (1<<b) >= n ----
    xorq %r8, %r8
    movq $1, %rax
.bits_loop:
    cmpq %r12, %rax
    jge .bits_done
    shlq $1, %rax
    incq %r8
    jmp .bits_loop
.bits_done:

    # ---- bit-reversal permutation: copy x -> y ----
    xorq %r9, %r9              # i
.perm_outer:
    cmpq %r12, %r9
    jge .perm_done
    xorq %r10, %r10            # r accumulator
    xorq %rbx, %rbx            # b counter
    movq %r9, %rbp              # working copy of i
.perm_inner:
    cmpq %r8, %rbx
    jge .perm_inner_done
    movq %rbp, %rax
    andq $1, %rax                # bit b of i
    movq %r8, %rcx
    subq $1, %rcx
    subq %rbx, %rcx              # bits-1-b
    shlq %cl, %rax
    orq %rax, %r10
    shrq $1, %rbp
    incq %rbx
    jmp .perm_inner
.perm_inner_done:
    leaq (%r9,%r9), %rax        # 2*i
    leaq (%r14,%rax,8), %rdx    # &x[2*i]
    leaq (%r10,%r10), %rax      # 2*r
    leaq (%r15,%rax,8), %rcx    # &y[2*r]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    incq %r9
    jmp .perm_outer
.perm_done:

    # ---- main FFT butterfly loops ----
    movq $2, %rax
.len_check:
    cmpq %r12, %rax
    jg .fft_done
    movq %rax, %r11             # len
    movq %r11, %r9
    shrq $1, %r9                 # half = len/2
    movq %r12, %rax
    xorq %rdx, %rdx
    divq %r11                    # rax = n/len (exact)
    movq %rax, %r10              # step

    xorq %rbx, %rbx              # s
.s_loop:
    cmpq %r12, %rbx
    jge .s_loop_done

    xorq %r8, %r8                 # j
.j_loop:
    cmpq %r9, %r8
    jge .j_loop_done

    movq %r8, %rax
    imulq %r10, %rax              # j*step
    leaq (%rax,%rax), %rax        # 2*j*step
    leaq (%r13,%rax,8), %rdi      # &tw[2*j*step]
    movsd (%rdi), %xmm0            # wr
    movsd 8(%rdi), %xmm1           # wi

    leaq (%rbx,%r8), %rax         # s+j
    leaq (%rax,%rax), %rax        # 2*(s+j)
    leaq (%r15,%rax,8), %rsi      # a pointer

    leaq (%rbx,%r8), %rax         # s+j
    addq %r9, %rax                 # s+j+half
    leaq (%rax,%rax), %rax        # 2*(s+j+half)
    leaq (%r15,%rax,8), %rdi      # b pointer

    movsd (%rsi), %xmm4             # a0
    movsd 8(%rsi), %xmm5            # a1
    movsd (%rdi), %xmm2             # b0
    movsd 8(%rdi), %xmm3            # b1

    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6               # wr*b0
    movsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7               # wi*b1
    subsd %xmm7, %xmm6               # tr = wr*b0 - wi*b1

    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7               # wr*b1
    movsd %xmm1, %xmm8
    mulsd %xmm2, %xmm8               # wi*b0
    addsd %xmm8, %xmm7               # ti = wr*b1 + wi*b0

    movsd %xmm4, %xmm8
    subsd %xmm6, %xmm8               # a0 - tr
    movsd %xmm8, (%rdi)
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8               # a1 - ti
    movsd %xmm8, 8(%rdi)

    addsd %xmm6, %xmm4                # a0 + tr
    movsd %xmm4, (%rsi)
    addsd %xmm7, %xmm5                # a1 + ti
    movsd %xmm5, 8(%rsi)

    incq %r8
    jmp .j_loop
.j_loop_done:
    addq %r11, %rbx
    jmp .s_loop
.s_loop_done:
    movq %r11, %rax
    shlq $1, %rax
    jmp .len_check
.fft_done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size fft, .-fft
