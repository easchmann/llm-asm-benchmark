.globl trmv
.text
trmv:
    xorq    %r8, %r8               # i = 0

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # row pointer = L + i*n*8
    movq    %r8, %r9
    imulq   %rdi, %r9              # r9 = i*n
    leaq    (%rsi,%r9,8), %r10     # r10 = row pointer

    # count = i + 1 elements to process
    leaq    1(%r8), %rax           # rax = count
    movq    %rax, %r9
    andq    $-4, %r9                # r9 = count rounded down to multiple of 4

    xorq    %r11, %r11
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator

.Lvec_loop:
    cmpq    %r9, %r11
    jge     .Lreduce
    vmovupd (%r10,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Lvec_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of 4 vector lanes

.Lscalar_loop:
    cmpq    %rax, %r11
    jge     .Lstore
    vmovsd  (%r10,%r11,8), %xmm1
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    ret
