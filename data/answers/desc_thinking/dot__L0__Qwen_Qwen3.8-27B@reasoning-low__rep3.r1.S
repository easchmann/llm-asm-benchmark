    .globl dot
    .type dot, @function
    .p2align 4

dot:
    mov     %rdi, %rcx          # rcx = n
    mov     %rsi, %rax          # rax = x
    # rdx = y

    vpxor   %ymm0, %ymm0, %ymm0  # accumulator = 0

    # Main loop: process 4 doubles per iteration
    mov     %rcx, %rdi
    shr     $2, %rdi            # rdi = n / 4
    test    %rdi, %rdi
    jz      .Lremainder

.Lloop:
    vmovupd (%rax), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rax
    add     $32, %rdx
    dec     %rdi
    jnz     .Lloop

.Lremainder:
    vzeroupper
    mov     %rcx, %rdi
    and     $3, %rdi            # rdi = n % 4
    test    %rdi, %rdi
    jz      .Lreduce

.Lrem_loop:
    movsd   (%rax), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0       # accumulate into first lane
    add     $8, %rax
    add     $8, %rdx
    dec     %rdi
    jnz     .Lrem_loop

.Lreduce:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    addpd      %xmm1, %xmm0         # xmm0 = [a+c, b+d]
    movhlps    %xmm0, %xmm1         # xmm1.low = b+d
    addsd      %xmm1, %xmm0         # xmm0.low = a+b+c+d

    ret

    .size dot, .-dot
