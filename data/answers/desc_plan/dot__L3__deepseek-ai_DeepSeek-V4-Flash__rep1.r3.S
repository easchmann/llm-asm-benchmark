    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y

    xorpd %xmm0, %xmm0          # zero accumulator for vector sum
    xorpd %xmm1, %xmm1          # zero temp for tail

    cmp $4, %rdi
    jl .Ltail_only              # if n < 4, only scalar tail

    mov %rdi, %rax
    shr $2, %rax                # rax = n/4 (number of vector iterations)
    xor %rcx, %rcx              # loop counter

.Lloop:
    # Use scale factor 8 (double) and index multiplied by 4 to get 32-byte stride
    vmovupd (%rsi,%rcx,8), %ymm2   # load 4 doubles from x, stride 8*4=32
    vmovupd (%rdx,%rcx,8), %ymm3   # load 4 doubles from y
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add $4, %rcx                 # advance index by 4 doubles (64 bytes)
    cmp %rax, %rcx
    jl .Lloop

    # Horizontal sum of the 4-lane vector accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    addsd %xmm1, %xmm0

    # Compute remainder = n & 3
    mov %rdi, %rax
    and $3, %rax
    jz .Ldone

    # Advance pointers to the end of the processed vector block
    mov %rdi, %r8
    and $~3, %r8                # number of fully processed elements
    shl $3, %r8                 # bytes = processed * 8
    add %r8, %rsi
    add %r8, %rdx

    # Scalar loop for the remainder (rax has count)
    xorpd %xmm1, %xmm1
.Lrem:
    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Lrem

    addsd %xmm1, %xmm0
    ret

.Ltail_only:
    # n < 4: pure scalar loop
    mov %rdi, %rax
    xorpd %xmm1, %xmm1
.Ltail:
    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Ltail
    movsd %xmm1, %xmm0

.Ldone:
    ret
