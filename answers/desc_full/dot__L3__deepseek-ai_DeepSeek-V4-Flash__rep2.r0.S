    .text
    .globl dot
dot:
    # System V: rdi = n, rsi = x, rdx = y
    # We will use ymm registers for vector processing.
    
    xorps %xmm0, %xmm0           # zero the accumulator (low part)
    xor %eax, %eax               # i = 0

    # Main vector loop: process 4 doubles at a time
    mov %rdi, %rcx
    shr $2, %rcx                 # vector_count = n / 4
    test %rcx, %rcx
    je .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    dec %rcx
    jnz .Lvector_loop

    # Reduce vector accumulator to scalar (horizontal sum)
    vhaddpd %ymm0, %ymm0, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm2, %ymm1, %ymm0
    vzeroupper

.Lscalar_loop:
    # Handle remaining elements (n % 4)
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    je .Ldone

.Lscalar_iter:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %rcx
    jnz .Lscalar_iter

.Ldone:
    ret
