    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    xorps    %xmm2, %xmm2        # scalar accumulator for small n / remainder

    cmp      $8, %rdi
    jl       .Lscalar

    # Vectorized path: use ymm0 as accumulator
    vzeroall                     # zero all ymm registers (ymm0..ymm15)
    mov       %rdi, %rcx
    shr       $3, %rcx           # number of 8-element chunks
    xor       %eax, %eax

.Lloop8:
    vmovupd   (%rsi,%rax,8), %ymm1
    vmulpd    %ymm1, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    add       $8, %rax
    dec       %rcx
    jnz       .Lloop8

    # Sum the four lanes of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    vpermilpd $0b01, %xmm0, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    # xmm0 now contains the sum of all 8*k elements

    # Handle remainder (n % 8)
    mov       %rdi, %rcx
    and       $7, %rcx           # remainder count
    jz        .Ldone_vect

    xor       %eax, %eax
.Lremainder:
    movsd     (%rsi,%rax,8), %xmm1
    mulsd     %xmm1, %xmm1
    addsd     %xmm1, %xmm0
    inc       %rax
    dec       %rcx
    jnz       .Lremainder
    jmp       .Ldone_vect

.Lscalar:
    xor       %eax, %eax
.Lscalar_loop:
    movsd     (%rsi,%rax,8), %xmm1
    mulsd     %xmm1, %xmm1
    addsd     %xmm1, %xmm0
    inc       %rax
    cmp       %rdi, %rax
    jl        .Lscalar_loop
    jmp       .Ldone_vect

.Ldone_vect:
    sqrtsd    %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
