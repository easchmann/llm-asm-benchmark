    .text
    .p2align 4
    .globl fft
    .type  fft, @function
fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # tw
    movq    %rdx, %r14          # x
    movq    %rcx, %r15          # y

    # ---- bit-reversal permutation: y[rev(i)] = x[i] ----
    xorl    %r9d, %r9d          # i
    xorl    %r10d, %r10d        # j = bitrev(i)
.Lcopy:
    movq    %r9, %rax
    shlq    $4, %rax            # 16 * i (one complex = 16 bytes)
    vmovupd (%r14,%rax), %xmm0
    movq    %r10, %rax
    shlq    $4, %rax
    vmovupd %xmm0, (%r15,%rax)

    movq    %r12, %rax
    shrq    $1, %rax            # k = n >> 1
.Lbit:
    testq   %r10, %rax
    jz      .Lbitdone
    xorq    %rax, %r10
    shrq    $1, %rax
    jmp     .Lbit
.Lbitdone:
    orq     %rax, %r10          # j = bitrev(i+1)
    addq    $1, %r9
    cmpq    %r12, %r9
    jb      .Lcopy

    cmpq    $2, %r12
    jb      .Ldone

    # ---- stage len = 2: twiddle factor is 1 ----
    xorl    %r9d, %r9d
.Lst2:
    movq    %r9, %rax
    shlq    $4, %rax
    vmovupd (%r15,%rax), %xmm0      # c0
    vmovupd 16(%r15,%rax), %xmm1    # c1
    vaddpd  %xmm1, %xmm0, %xmm2
    vsubpd  %xmm1, %xmm0, %xmm3
    vmovupd %xmm2, (%r15,%rax)
    vmovupd %xmm3, 16(%r15,%rax)
    addq    $2, %r9
    cmpq    %r12, %r9
    jb      .Lst2

    # ---- stages len = 4, 8, ..., n ----
    movq    $4, %rbx            # len
.Lstage:
    cmpq    %r12, %rbx
    ja      .Ldone
    movq    %rbx, %rbp
    shrq    $1, %rbp            # half = len / 2
    movq    %rbp, %r11
    shlq    $4, %r11            # half in bytes
    movq    %r12, %rax
    xorl    %edx, %edx
    divq    %rbx                # rax = n / len
    shlq    $4, %rax
    movq    %rax, %r8           # twiddle stride in bytes

    xorl    %r9d, %r9d          # i = block base index
.Lblock:
    movq    %r13, %rdx          # running twiddle pointer
    xorl    %r10d, %r10d        # j (two j's per iteration; half is even)
.Ljloop:
    leaq    (%r9,%r10), %rax
    shlq    $4, %rax
    leaq    (%r15,%rax), %rdi   # upper pair
    leaq    (%rdi,%r11), %rsi   # lower pair

    cmpq    $16, %r8
    jne     .Lstrided
    vmovupd (%rdx), %ymm1           # step == 1: two consecutive twiddles
    jmp     .Ltwok
.Lstrided:
    vmovupd (%rdx), %xmm1           # tw[j*step]
    vmovupd (%rdx,%r8), %xmm2       # tw[(j+1)*step]
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
.Ltwok:
    # ymm1 = [wr0, wi0, wr1, wi1]
    vmovupd (%rsi), %ymm0           # a = [ar0, ai0, ar1, ai1]
    vpermilpd $0x00, %ymm1, %ymm3   # [wr, wr] per complex
    vpermilpd $0x0F, %ymm1, %ymm4   # [wi, wi] per complex
    vpermilpd $0x05, %ymm0, %ymm5   # [ai, ar] per complex
    vmulpd  %ymm0, %ymm3, %ymm3     # [ar*wr, ai*wr]
    vmulpd  %ymm5, %ymm4, %ymm4     # [ai*wi, ar*wi]
    vaddsubpd %ymm4, %ymm3, %ymm3   # t = a*w = [ar*wr - ai*wi, ai*wr + ar*wi]

    vmovupd (%rdi), %ymm2           # b
    vaddpd  %ymm3, %ymm2, %ymm6
    vsubpd  %ymm3, %ymm2, %ymm7
    vmovupd %ymm6, (%rdi)           # upper = b + t
    vmovupd %ymm7, (%rsi)           # lower = b - t

    addq    %r8, %rdx
    addq    %r8, %rdx               # advance twiddles by 2*step complexes
    addq    $2, %r10
    cmpq    %rbp, %r10
    jb      .Ljloop

    addq    %rbx, %r9
    cmpq    %r12, %r9
    jb      .Lblock

    addq    %rbx, %rbx
    jmp     .Lstage

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
