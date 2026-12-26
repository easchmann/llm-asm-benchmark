.section .text
.globl dot
.type dot, @function
dot:
    # Initialize vector accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0

    # If n < 4, skip vector loop
    cmp     $4, %rdi
    jl      .Lscalar_init

    # Vector loop: process 4 doubles per iteration
    mov     %rdi, %rcx
    shr     $2, %rcx                # rcx = n / 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1           # load 4 doubles from x
    vmovupd (%rdx), %ymm2           # load 4 doubles from y
    vmulpd  %ymm1, %ymm2, %ymm3     # ymm3 = x * y
    vaddpd  %ymm3, %ymm0, %ymm0     # accumulate
    add     $32, %rsi               # advance pointers by 4*8 bytes
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

    # Reduce 4 partial sums in ymm0 to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    # Compute remainder (n % 4)
    mov     %rdi, %rcx
    and     $3, %rcx
    jz      .Lreturn

.Lscalar_init:
    # For n < 4, rcx = n (set here). For vector path, rcx already holds remainder.
    mov     %rdi, %rcx

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size dot, .-dot
