    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- compute log2(n) into r8 ----
    xorl    %r8d, %r8d
    movq    %rdi, %rax
1:
    cmpq    $1, %rax
    jbe     2f
    shrq    $1, %rax
    incq    %r8
    jmp     1b
2:
    # ---- bit-reversal copy: y[rev(j)] = x[j] ----
    xorl    %r9d, %r9d              # j = 0
.Lbr_loop:
    cmpq    %rdi, %r9
    jae     .Lbr_done
    xorl    %r10d, %r10d            # rev = 0
    movq    %r9, %r11               # t = j
    movq    %r8, %rax               # bit count
    testq   %rax, %rax
    jz      .Lbr_bits_done
.Lbr_bits:
    shlq    $1, %r10
    movq    %r11, %rbx
    andq    $1, %rbx
    orq     %rbx, %r10
    shrq    $1, %r11
    decq    %rax
    jnz     .Lbr_bits
.Lbr_bits_done:
    movq    %r9, %rax
    shlq    $4, %rax
    movupd  (%rdx,%rax), %xmm0
    movq    %r10, %rax
    shlq    $4, %rax
    movupd  %xmm0, (%rcx,%rax)
    incq    %r9
    jmp     .Lbr_loop
.Lbr_done:

    # ---- butterfly stages ----
    movq    %rdi, %r14
    shlq    $4, %r14
    addq    %rcx, %r14              # r14 = end of y
    movl    $1, %r8d                # half = 1
    movq    %rdi, %r10
    shrq    $1, %r10                # step = n/2

.Lstage:
    cmpq    %rdi, %r8
    jae     .Ldone
    movq    %r10, %r12
    shlq    $4, %r12                # tw stride in bytes
    movq    %r8, %r13
    shlq    $4, %r13                # half in bytes
    movq    %rcx, %r11              # block pointer

.Lblock:
    movq    %r11, %rbx              # pointer to y[i+k]
    movq    %rsi, %r15              # pointer to tw[k*step]
    movq    %r8, %rax               # k counter
.Lbfly:
    movsd   (%r15), %xmm0           # wr
    movsd   8(%r15), %xmm1          # wi
    movsd   (%rbx,%r13), %xmm2      # vr
    movsd   8(%rbx,%r13), %xmm3     # vi

    movapd  %xmm2, %xmm4
    mulsd   %xmm0, %xmm4            # vr*wr
    movapd  %xmm3, %xmm5
    mulsd   %xmm1, %xmm5            # vi*wi
    subsd   %xmm5, %xmm4            # tr = vr*wr - vi*wi

    mulsd   %xmm1, %xmm2            # vr*wi
    mulsd   %xmm0, %xmm3            # vi*wr
    addsd   %xmm3, %xmm2            # ti = vr*wi + vi*wr

    movsd   (%rbx), %xmm6           # ur
    movsd   8(%rbx), %xmm7          # ui

    movapd  %xmm6, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, (%rbx)           # ur + tr
    subsd   %xmm4, %xmm6
    movsd   %xmm6, (%rbx,%r13)      # ur - tr

    movapd  %xmm7, %xmm9
    addsd   %xmm2, %xmm9
    movsd   %xmm9, 8(%rbx)          # ui + ti
    subsd   %xmm2, %xmm7
    movsd   %xmm7, 8(%rbx,%r13)     # ui - ti

    addq    $16, %rbx
    addq    %r12, %r15
    decq    %rax
    jnz     .Lbfly

    addq    %r13, %r11
    addq    %r13, %r11              # next block
    cmpq    %r14, %r11
    jb      .Lblock

    shlq    $1, %r8                 # half *= 2
    shrq    $1, %r10                # step /= 2
    jmp     .Lstage

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
