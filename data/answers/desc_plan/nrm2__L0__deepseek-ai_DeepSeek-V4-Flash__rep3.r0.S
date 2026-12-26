.globl nrm2
.section .text

nrm2:
    # rdi = n, rsi = x
    xor %ecx, %ecx              # byte offset = 0
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0

    # Compute main vector iterations = n / 4
    mov %rdi, %rax
    shr $2, %rax                # rax = n / 4

    test %rax, %rax
    jz .tail                    # if no full vectors, go to tail

.Lloop:
    vmovupd (%rsi, %rcx), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rcx
    dec %rax
    jnz .Lloop

.tail:
    # Handle remaining elements (n % 4)
    mov %rdi, %rax
    and $3, %rax                # rax = n % 4

    test %rax, %rax
    jz .reduce

    # If 2+ remaining, process two using SSE
    cmp $2, %rax
    jl .one_left

    vmovupd (%rsi, %rcx), %xmm1
    vmulpd %xmm1, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    add $16, %rcx
    sub $2, %rax

    # If exactly 2 were processed, we are done, else one left
    jz .reduce

.one_left:
    # One element remains
    vmovsd (%rsi, %rcx), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.reduce:
    # Horizontal add across ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Compute sqrt
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Return
    ret
