.globl trmv
.text
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8          # i = 0
.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector
    xorq    %r9, %r9             # j = 0

    # row base pointer: L + i*n*8
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r10   # r10 = &L[i*n]

    movq    %r8, %r11
    incq    %r11                  # number of elements this row (j <= i -> i+1 elements)

    movq    %r11, %rax
    andq    $-4, %rax             # rax = largest multiple of 4 <= r11

.Lvec_loop:
    cmpq    %rax, %r9
    jge     .Lvec_done
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r9
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm0 into scalar xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.Lscalar_loop:
    cmpq    %r11, %r9
    jge     .Lstore
    vmovsd  (%r10,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    ret
