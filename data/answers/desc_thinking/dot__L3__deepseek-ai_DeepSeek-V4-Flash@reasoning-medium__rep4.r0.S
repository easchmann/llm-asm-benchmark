    .text
    .globl dot
    .type dot, @function
dot:
    # n in %rdi, x in %rsi, y in %rdx
    test    %rdi, %rdi
    jle     .Lreturn_zero          # return 0.0 if n <= 0 (though n >= 1 by spec)

    # Number of 4-element blocks: n >> 2
    mov     %rdi, %rax
    shr     $2, %rax

    # Accumulator (YMM0) = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Loop counter = number of blocks
    mov     %rax, %rcx
    test    %rcx, %rcx
    jz      .Lreduce               # if no 4‑element blocks, go directly to tail

.Lloop:
    vmovupd (%rsi), %ymm1          # load 4 doubles from x
    vmovupd (%rdx), %ymm2          # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm2    # multiply element‑wise
    vaddpd  %ymm2, %ymm0, %ymm0    # accumulate
    add     $32, %rsi              # advance pointers by 4*8 bytes
    add     $32, %rdx
    dec     %rcx
    jnz     .Lloop

.Lreduce:
    # Horizontal sum of YMM0 (four doubles) into XMM0[0]
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # low + high (two doubles)
    vhaddpd %xmm0, %xmm0, %xmm0    # sum the two lanes

    # Handle the remainder (n % 4)
    mov     %rdi, %rax
    and     $3, %rax
    jz      .Ldone

.Lscalar:
    vmovsd  (%rsi), %xmm1          # load double from x
    vmulsd  (%rdx), %xmm1, %xmm1   # multiply by double from y
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Lscalar

.Ldone:
    vzeroupper                     # avoid AVX‑SSE transition penalty
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   dot, .-dot
