    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    xorps    %xmm0, %xmm0        # accumulator for dot product (zero)

    # Handle small n with scalar loop
    cmp      $8, %rdi
    jl       .Lscalar

    # Vectorized loop (8 doubles at a time)
    vzeroall                     # zero all ymm registers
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

    # Sum the four lanes of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    vpermilpd $0b01, %xmm0, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    vmovapd   %xmm0, %xmm2       # keep sum in xmm2

    # Handle remainder (n % 8)
    mov       $8, %rcx
    and       $7, %rdi           # remainder count
    jz        .Ldone_vector
    xor       %eax, %eax
.Lremainder:
    vmovsd    (%rsi,%rax,8), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm2   # sum += x[i]^2
    inc       %rax
    dec       %rdi
    jnz       .Lremainder
    jmp       .Ldone

.Lscalar:
    xorps    %xmm0, %xmm0
    xor      %eax, %eax
.Lscalar_loop:
    movsd    (%rsi,%rax,8), %xmm1
    mulsd    %xmm1, %xmm1
    addsd    %xmm1, %xmm0
    inc      %rax
    cmp      %rdi, %rax
    jl       .Lscalar_loop
    jmp      .Ldone

.Ldone_vector:
    movapd   %xmm2, %xmm0

.Ldone:
    # compute sqrt
    sqrtsd   %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
