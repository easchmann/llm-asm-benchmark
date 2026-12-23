.globl scal
.text

scal:
    # System V: n -> rdi, x -> rsi, a -> xmm0
    # Compute n & ~3 (number of elements processed with AVX)
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n & -4

    # Broadcast a into all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: i = 0
    xorl    %ecx, %ecx
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_tail

    # Load 4 doubles, multiply, store back
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_tail:
    # Scalar loop for remaining n % 4 elements
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_loop:
    # Load one double, multiply by a (low lane of ymm0)
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
