.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    xorps %xmm0, %xmm0          # zero accumulator
    vzeroupper                  # clear upper parts of ymm registers

    # Vector loop
    mov %rdi, %rax
    and $~3, %rax               # rax = n - (n mod 4)
    xor %rcx, %rcx              # i = 0
    test %rax, %rax
    jz  .Lscalar                # if n < 4, skip

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add $4, %rcx
    cmp %rax, %rcx
    jl  .Lvector

    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar:
    # Scalar loop for remaining elements
    cmp %rdi, %rcx
    jge .Ldone
.Lscalar_loop:
    # load x[i] and y[i], multiply, add to accumulator
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl  .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
