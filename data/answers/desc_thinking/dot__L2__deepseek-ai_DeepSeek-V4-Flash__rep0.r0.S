    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    xorps %xmm0, %xmm0               # sum = 0.0

    # Check for large n to use AVX2 path
    cmp $8, %rdi
    jl  .Lscalar

    # Vectorized path: process 4 doubles at a time (ymm)
    mov %rdi, %rax
    and $~3, %rax                    # number of elements processed vectorized
    xor %rcx, %rcx                   # i = 0

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add $4, %rcx
    cmp %rax, %rcx
    jl  .Lvector_loop

    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Handle remainder (n % 4)
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz  .Ldone
    lea (%rsi,%rcx,8), %rsi
    lea (%rdx,%rcx,8), %rdx
    mov %rax, %rdi
    jmp .Lscalar_rem

.Lscalar:
    xorps %xmm0, %xmm0               # sum = 0.0
    xor %rcx, %rcx

.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl  .Lscalar_loop
    ret

.Lscalar_rem:
    # scalar loop for remainder
    xor %rcx, %rcx
.Lrem_loop:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl  .Lrem_loop

.Ldone:
    ret

    .size dot, .-dot
