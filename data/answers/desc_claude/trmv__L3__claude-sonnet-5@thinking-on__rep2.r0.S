.globl trmv
.text
.p2align 4
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8            # i = 0

.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone

    # row pointer = L + i*n  (elements)
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r9   # r9 = &L[i*n]

    movq    %r8, %r11
    incq    %r11                 # r11 = i+1  (number of elements in this row)

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator

    xorq    %r10, %r10           # j = 0
    movq    %r11, %rax
    andq    $-4, %rax            # rax = largest multiple of 4 <= r11

.Lvec:
    cmpq    %rax, %r10
    jge     .Lvec_done
    vmovupd (%r9,%r10,8), %ymm1
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Lvec

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] now holds the vector-part sum

.Lscalar:
    cmpq    %r11, %r10
    jge     .Lstore
    vmovsd  (%r9,%r10,8), %xmm1
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
