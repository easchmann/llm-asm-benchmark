    .file   "scal.s"
    .globl  scal
    .type   scal, @function

scal:
    # System V calling convention:
    #   rdi = n
    #   rsi = x
    #   xmm0 = a

    # rax = n & ~3 (number of elements for vector part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a to all 4 lanes of ymm0
    # Need a memory location. Use a temp slot on the stack.
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp           # 16 bytes of stack space for temp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0

    # rcx = 0 initially (start index for scalar tail)
    xorl    %ecx, %ecx

    # If there are vector iterations
    testq   %rax, %rax
    je      .Lskip_vector

    # Vector loop
.Lvector:
    leaq    (%rsi, %rcx, 8), %r8
    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector

.Lskip_vector:
    # Now rcx is the index where the scalar tail starts
    # Process from rcx to n-1 (exclusive)
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar:
    leaq    (%rsi, %rcx, 8), %r8
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar

.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %rbp
    ret

    .size   scal, .-scal
