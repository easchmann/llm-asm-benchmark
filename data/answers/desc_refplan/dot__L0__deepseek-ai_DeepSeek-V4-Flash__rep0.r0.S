.text
.globl dot
.type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    xor    %eax, %eax
    mov    %rdi, %rcx
    and    $-4, %rax          # rax = n & ~3 (number of full vector iterations)

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    test   %rax, %rax
    jz     .Lscalar           # if rax == 0, skip vector loop

    xor    %rcx, %rcx         # i = 0
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector_loop

    # Reduce ymm0 to xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar:
    # Continue with scalar tail
    mov    %rax, %rcx
    cmp    %rdi, %rcx
    jge    .Ldone
.Lscalar_loop:
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rcx
    cmp    %rdi, %rcx
    jl     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size dot, .-dot
