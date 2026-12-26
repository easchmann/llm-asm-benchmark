.text
.globl fft
.type fft,@function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r8      # n
    movq %rsi, %r9       # tw
    movq %rdx, %r10      # x
    movq %rcx, %r11      # y

    cmpq $1, %r8
    jne .Lgeneral

    # n == 1: y[0] = x[0]
    movsd 0(%r10), %xmm0
    movsd 8(%r10), %xmm1
    movsd %xmm0, 0(%r11)
    movsd %xmm1, 8(%r11)
    jmp .Ldone

.Lgeneral:
    movq %r8, %r12
    sarq $1, %r12        # r12 = n/2

    xorq %r13, %r13      # k = 0
.Lkloop:
    cmpq %r8, %r13
    jge .Ldone

    xorpd %xmm8, %xmm8   # acc_re
    xorpd %xmm9, %xmm9   # acc_im

    xorq %rbp, %rbp       # idx = 0 (j*k mod n), starts at j=0
    xorq %r14, %r14       # j = 0
.Ljloop:
    cmpq %r8, %r14
    jge .Ljdone

    # load x[j]
    movq %r14, %rax
    shlq $4, %rax         # j*16
    movsd 0(%r10,%rax), %xmm0   # x_re
    movsd 8(%r10,%rax), %xmm1   # x_im

    # determine w(idx): if idx < n/2 use tw[idx] else -tw[idx-n/2]
    movq %rbp, %r15
    cmpq %r12, %r15
    jl .Llow
    subq %r12, %r15
    movq %r15, %rax
    shlq $4, %rax
    movsd 0(%r9,%rax), %xmm2
    movsd 8(%r9,%rax), %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm2, %xmm4
    movapd %xmm4, %xmm2
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    movapd %xmm4, %xmm3
    jmp .Lwdone
.Llow:
    movq %r15, %rax
    shlq $4, %rax
    movsd 0(%r9,%rax), %xmm2
    movsd 8(%r9,%rax), %xmm3
.Lwdone:
    # complex multiply (xmm0,xmm1) * (xmm2,xmm3) -> accumulate into xmm8,xmm9
    # re = x_re*w_re - x_im*w_im
    # im = x_re*w_im + x_im*w_re
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5    # x_re*w_re
    movsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6    # x_im*w_im
    subsd %xmm6, %xmm5    # re
    addsd %xmm5, %xmm8

    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5    # x_re*w_im
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6    # x_im*w_re
    addsd %xmm6, %xmm5    # im
    addsd %xmm5, %xmm9

    # idx += k, wrap mod n
    addq %r13, %rbp
    cmpq %r8, %rbp
    jl .Lnowrap
    subq %r8, %rbp
.Lnowrap:

    incq %r14
    jmp .Ljloop
.Ljdone:
    movq %r13, %rax
    shlq $4, %rax
    movsd %xmm8, 0(%r11,%rax)
    movsd %xmm9, 8(%r11,%rax)

    incq %r13
    jmp .Lkloop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size fft, .-fft
