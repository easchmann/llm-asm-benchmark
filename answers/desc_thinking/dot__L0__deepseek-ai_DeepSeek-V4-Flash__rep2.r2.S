    .text
    .globl dot
dot:
    # rdi = n, rsi = x, rdx = y
    xorps   %xmm0, %xmm0        # scalar accumulator

    cmp     $0, %rdi
    jle     .Ldone

    # If n < 8, use scalar path
    cmp     $8, %rdi
    jl      .Lscalar

    # Vectorized path using AVX2
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator 1
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator 2

    # r8 = n & ~7 (largest multiple of 8 <= n)
    mov     %rdi, %r8
    and     $-8, %r8
    mov     %r8, %rcx             # vector loop count
    xor     %rax, %rax            # index

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 32(%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    add     $8, %rax
    cmp     %rax, %rcx
    jne     .Lvector_loop

    # Combine accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal sum of ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    
    # Extract scalar and add to scalar accumulator
    vmovsd  %xmm0, %xmm0, %xmm1
    vzeroupper
    addsd   %xmm1, %xmm1  # sum both elements

    # Handle remainder
    mov     %rdi, %r8
    and     $7, %r8
    je      .Ldone

    # Update pointers to remainder
    lea     (%rsi,%rax,8), %rsi
    lea     (%rdx,%rax,8), %rdx
    mov     %r8, %rdi

.Lscalar:
    xor     %rax, %rax
.Lscalar_loop:
    test    %rdi, %rdi
    jle     .Ldone
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    dec     %rdi
    jmp     .Lscalar_loop

.Ldone:
    ret
