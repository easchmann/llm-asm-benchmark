    .text
    .globl dot
dot:
    # rdi = n, rsi = x, rdx = y
    xor    %eax, %eax
    vpxor  %ymm0, %ymm0, %ymm0

    # rax = n & -4  (floor to multiples of 4)
    mov    %rdi, %rax
    and    $-4, %rax

    # vector loop
    xor    %rcx, %rcx
.Lvector:
    cmpq   %rax, %rcx
    jae    .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add    $4, %rcx
    jmp    .Lvector

.Lreduce:
    # combine upper 128 and lower 128
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # combine two lanes of xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vzeroupper

    # scalar loop for remaining elements
.Lscalar:
    cmpq   %rdi, %rcx
    jae    .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add    $1, %rcx
    jmp    .Lscalar

.Ldone:
    ret

    .size dot, .-dot
