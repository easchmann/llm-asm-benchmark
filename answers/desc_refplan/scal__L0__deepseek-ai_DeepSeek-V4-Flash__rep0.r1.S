    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    testq   %rdi, %rdi
    jle     .Ldone                  # if n <= 0, return (though n>=1 per spec)

    # Broadcast a into ymm0 for the vector loop
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4  (number of elements for vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Initialize i = 0 for vector loop
    xorl    %ecx, %ecx

    # If no vector part, skip vector loop
    testq   %rax, %rax
    je      .Lscalar

    # vector loop: for i = 0; i < rax; i += 4
.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1   # load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1    # multiply by a
    vmovupd %ymm1, (%rsi,%rcx,8)   # store back
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector

.Lscalar:
    # scalar tail loop: i = rax; i < n; i++
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1   # load double
    vmulsd  %xmm0, %xmm1, %xmm1    # multiply by a (low lane of ymm0)
    vmovsd  %xmm1, (%rsi,%rcx,8)   # store back
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
