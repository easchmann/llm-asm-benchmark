.globl dot
dot:
    vxorpd %ymm0, %ymm0, %ymm0          # zero vector accumulator

    mov %rdi, %rcx                      # rcx = n
    shr $2, %rcx                        # rcx = n/4  (number of 4-element blocks)
    xor %rax, %rax                      # i = 0 (element index)

    test %rcx, %rcx
    jz .Lremainder                      # if no blocks, skip vector loop

.Lvec:
    vmovupd (%rsi,%rax,8), %ymm1        # load 4 x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2        # load 4 y[i..i+3]
    vmulpd %ymm2, %ymm1, %ymm1          # multiply elementwise
    vaddpd %ymm1, %ymm0, %ymm0          # accumulate into ymm0

    add $4, %rax                        # i += 4
    dec %rcx
    jnz .Lvec

    # horizontal reduction of ymm0 (4 doubles) to xmm0
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = high 128 bits (2 doubles)
    vaddpd %xmm1, %xmm0, %xmm2          # xmm2[0]=low[0]+high[0], xmm2[1]=low[1]+high[1]
    vunpckhpd %xmm2, %xmm2, %xmm1       # xmm1[0] = xmm2[1]
    vaddsd %xmm1, %xmm2, %xmm0          # xmm0 = sum of all 4

.Lremainder:
    mov %rdi, %r8
    and $3, %r8                         # r8 = n % 4
    test %r8, %r8
    jz .Ldone

.Lrem:
    movsd (%rsi,%rax,8), %xmm1          # load scalar x[i]
    movsd (%rdx,%rax,8), %xmm2          # load scalar y[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0                  # add to scalar accumulator
    inc %rax
    dec %r8
    jnz .Lrem

.Ldone:
    ret
