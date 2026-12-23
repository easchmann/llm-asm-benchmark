    .text
    .globl trmv
    .type trmv, @function
trmv:
    # RDI = n, RSI = L, RDX = x, RCX = y
    movq    %rsi, %r8              # current row pointer
    movq    %rdi, %r9
    salq    $3, %r9                # row stride = 8*n bytes
    movq    %rcx, %r11             # current output element
    xorl    %r10d, %r10d           # i = 0
    movl    $1, %esi               # k = i + 1 = 1

.Lrow_loop:
    movq    %rsi, %rcx
    andq    $-4, %rcx              # vecEnd = k rounded down to a multiple of 4
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator
    xorl    %eax, %eax             # j = 0

    testq   %rcx, %rcx
    je      .Lreduce

.Lvector_loop:
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvector_loop

.Lreduce:
    # Sum the four lanes of YMM0 into the low double of XMM0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # RAX already equals vecEnd; process the remaining k mod 4 elements.
.Lscalar_tail:
    cmpq    %rsi, %rax
    jge     .Lstore
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%r11)
    addq    %r9, %r8               # next row of L
    addq    $8, %r11               # next element of y
    incq    %rsi                   # ++k
    incq    %r10                   # ++i
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
