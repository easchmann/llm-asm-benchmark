.text
.globl dot
dot:
    xorps %xmm0, %xmm0           # sum = 0.0

    # Compute chunks and remainder
    mov %rdi, %r8                # r8 = n
    and $3, %r8                  # r8 = n % 4 (remainder)
    shr $2, %rdi                 # rdi = n / 4 (number of 4‑element chunks)
    test %rdi, %rdi
    jz .Ltail

    # Main vector loop: process 4 doubles per iteration
    vxorpd %ymm1, %ymm1, %ymm1   # vector accumulator = 0
    mov %rdi, %rcx               # loop counter = chunks
.Lloop:
    vmovupd (%rsi), %ymm2        # load x[i..i+3]
    vmovupd (%rdx), %ymm3        # load y[i..i+3]
    vmulpd %ymm2, %ymm3, %ymm2   # multiply element‑wise
    vaddpd %ymm2, %ymm1, %ymm1   # accumulate
    add $32, %rsi                # advance x pointer by 4 doubles
    add $32, %rdx                # advance y pointer by 4 doubles
    dec %rcx
    jnz .Lloop

    # Reduce ymm1 to a scalar and add to the running sum
    vextractf128 $1, %ymm1, %xmm2       # high half -> xmm2
    vmovapd %xmm1, %xmm3                # low half -> xmm3
    vaddpd %xmm2, %xmm3, %xmm3          # pairwise sums
    vunpckhpd %xmm3, %xmm3, %xmm4       # duplicate upper element
    vaddsd %xmm4, %xmm3, %xmm3          # total of vector partial sums
    vaddsd %xmm3, %xmm0, %xmm0          # add to overall sum

.Ltail:
    test %r8, %r8
    jz .Ldone

.Ltail_loop:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %r8
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret
