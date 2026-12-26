    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi=n, rsi=tw, rdx=x, rcx=y
fft:
    push %r12
    push %r13
    push %r14

    # ---- bit-reversal copy x -> y ----
    bsfq %rdi, %r8              # r8 = log2(n)
    xorq %r9, %r9               # i = 0
1:
    cmpq %rdi, %r9
    jae 4f
    xorq %r10, %r10             # rev = 0
    movq %r9, %r11
    movq %r8, %rax
    testq %rax, %rax
    jz 3f
2:
    shrq $1, %r11
    adcq %r10, %r10
    decq %rax
    jnz 2b
3:
    movq %r9, %rax
    shlq $4, %rax
    movups (%rdx,%rax), %xmm0
    shlq $4, %r10
    movups %xmm0, (%rcx,%r10)
    incq %r9
    jmp 1b
4:
    # ---- butterfly stages, in place on y ----
    movq $2, %r8                # len
    movq %rdi, %r10
    shlq $3, %r10               # twiddle stride in bytes = (n/len)*16
5:  # stage
    cmpq %rdi, %r8
    ja 9f
    movq %r8, %r9
    shrq $1, %r9                # half
    movq %r9, %r14
    shlq $4, %r14               # half in bytes
    xorq %r11, %r11             # base
6:  # block
    cmpq %rdi, %r11
    jae 8f
    movq %r11, %r13
    shlq $4, %r13
    addq %rcx, %r13             # &y[base]
    movq %rsi, %r12             # twiddle ptr
    movq %r9, %rax              # j counter
7:  # inner
    movupd (%r12), %xmm0        # (wr, wi)
    movupd (%r13,%r14), %xmm1   # (vr, vi)
    movapd %xmm1, %xmm2
    unpcklpd %xmm2, %xmm2       # (vr, vr)
    unpckhpd %xmm1, %xmm1       # (vi, vi)
    mulpd %xmm0, %xmm2          # (vr*wr, vr*wi)
    shufpd $1, %xmm0, %xmm0     # (wi, wr)
    mulpd %xmm0, %xmm1          # (vi*wi, vi*wr)
    vaddsubpd %xmm1, %xmm2, %xmm2   # (vr*wr - vi*wi, vr*wi + vi*wr)
    movupd (%r13), %xmm3
    movapd %xmm3, %xmm4
    addpd %xmm2, %xmm3
    subpd %xmm2, %xmm4
    movupd %xmm3, (%r13)
    movupd %xmm4, (%r13,%r14)
    addq $16, %r13
    addq %r10, %r12
    decq %rax
    jnz 7b
    addq %r8, %r11
    jmp 6b
8:
    shlq $1, %r8
    shrq $1, %r10
    jmp 5b
9:
    pop %r14
    pop %r13
    pop %r12
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
