.globl scal
scal:
    # rdi = n
    # xmm0 = a
    # rsi = x

    # Broadcast a into all lanes of ymm0
    vpermilpd $0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # Handle main AVX loop (4 doubles at a time)
    mov %rdi, %rcx
    shr $2, %rcx               # rcx = n / 4
    xor %r8d, %r8d             # byte offset = 0

.Lloop4:
    test %rcx, %rcx
    jz .Ldone4
    vmovupd (%rsi,%r8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%r8)
    add $32, %r8
    dec %rcx
    jnz .Lloop4

.Ldone4:
    # Determine remaining elements (n % 4)
    mov %rdi, %rdx
    and $3, %rdx

    # Handle 2-element lump if remainder >= 2
    cmp $2, %rdx
    jl .Lscalar
    vmovupd (%rsi,%r8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi,%r8)
    add $16, %r8
    sub $2, %rdx

.Lscalar:
    # Handle remaining 1 element if needed
    test %rdx, %rdx
    jz .Lfinish
    movsd (%rsi,%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%r8)

.Lfinish:
    vzeroupper
    ret
