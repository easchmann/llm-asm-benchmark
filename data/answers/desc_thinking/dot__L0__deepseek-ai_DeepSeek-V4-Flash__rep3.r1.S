.globl dot
dot:
    # rdi = n
    # rsi = x
    # rdx = y

    xorps   %xmm0, %xmm0          # sum = 0.0

    # If n < 8, handle entirely in scalar loop
    cmp     $8, %rdi
    jl      .Lscalar_init

    # Vectorized loop: process 4 doubles at a time (32 bytes per iteration)
    mov     %rdi, %r8
    shr     $2, %r8               # r8 = number of 4-double chunks
    shl     $5, %r8               # each chunk is 32 bytes

    xor     %rax, %rax            # offset = 0

.Lvector_loop:
    vmovupd (%rsi,%rax), %ymm1
    vmovupd (%rdx,%rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rax
    cmp     %r8, %rax
    jne     .Lvector_loop

    # Reduce 4 double accumulators to 1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Remaining elements = n % 4
    mov     %rdi, %rcx
    and     $3, %rcx              # rcx = n % 4
    jz      .Ldone                # if zero, done

    # Adjust pointers to after the vectorized part
    lea     (%rsi,%rax), %rsi
    lea     (%rdx,%rax), %rdx
    mov     %rcx, %rdi

    jmp     .Lscalar_init

.Lscalar_init:
    vxorpd  %xmm1, %xmm1, %xmm1   # scalar accumulator = 0.0

.Lscalar_loop:
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

    vaddsd  %xmm1, %xmm0, %xmm0

.Ldone:
    ret
