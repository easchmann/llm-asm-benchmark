.text
.globl trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8          # i = 0

.Louter:
    # row base pointer: L + i*n
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r9   # r9 = &L[i*n]

    vxorpd  %xmm0, %xmm0, %xmm0  # scalar accumulator
    vxorpd  %ymm1, %ymm1, %ymm1  # vector accumulator

    xorq    %r10, %r10        # j = 0
    movq    %r8, %r11
    addq    $1, %r11          # r11 = i+1 (count of elements)

    movq    %r11, %rax
    andq    $-4, %rax         # rax = count rounded down to multiple of 4

    testq   %rax, %rax
    jz      .Lvec_done

.Lvec_loop:
    vmovupd (%r9,%r10,8), %ymm2      # L[i*n + j .. j+3]
    vmovupd (%rdx,%r10,8), %ymm3     # x[j .. j+3]
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    cmpq    %rax, %r10
    jb      .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %r11, %r10
    jae     .Lstore
    vmovsd  (%r9,%r10,8), %xmm2
    vmovsd  (%rdx,%r10,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Louter

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
