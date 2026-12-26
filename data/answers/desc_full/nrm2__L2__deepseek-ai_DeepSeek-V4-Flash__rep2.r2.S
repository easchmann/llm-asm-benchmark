    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Handle small n directly
    cmp     $8, %rdi
    jl      .Lscalar_path

    # Vectorized path
    vzeroall                     # zero all ymm registers
    mov     %rdi, %rcx
    shr     $3, %rcx            # number of 8-element chunks
    xor     %eax, %eax

.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $8, %rax
    dec     %rcx
    jnz     .Lloop8

    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0b01, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # xmm0 now has sum of all 8*k elements

    # Process remainder
    mov     %rdi, %rcx
    and     $7, %rcx
    jz      .Lsqrt

    # Remainder elements start at index rax
    xor     %edx, %edx
.Lremainder:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    inc     %edx
    cmp     %ecx, %edx
    jl      .Lremainder
    jmp     .Lsqrt

.Lscalar_path:
    xorps   %xmm0, %xmm0
    xor     %eax, %eax
.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop

.Lsqrt:
    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
