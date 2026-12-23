.globl dot
dot:
    # x in %rdi, y in %rsi, n in %rdx
    vxorpd %xmm0, %xmm0, %xmm0  # accumulator = 0

    # Process 8 doubles at a time using AVX2
    mov %rdx, %rcx              # rcx = n
    shr $3, %rcx                # rcx = n / 8 (number of 8-double chunks)
    je .Lremainder              # if rcx == 0, skip vector loop

    vxorpd %ymm1, %ymm1, %ymm1  # ymm1 = 0 (accumulator for 8 lanes)
    
.Lloop8:
    vmovupd (%rdi), %ymm3       # load 8 doubles from x
    vmovupd (%rsi), %ymm4       # load 8 doubles from y
    vmulpd %ymm4, %ymm3, %ymm3  # multiply lanes
    vaddpd %ymm3, %ymm1, %ymm1  # add to accumulator
    add $32, %rdi               # advance x by 8 doubles
    add $32, %rsi               # advance y by 8 doubles
    dec %rcx
    jne .Lloop8

    # Sum all 8 lanes into one
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1  # combine high and low 128-bit halves
    vpermilpd $1, %xmm1, %xmm3  # swap lanes
    vaddpd %xmm3, %xmm1, %xmm1  # combine
    vmovapd %xmm1, %xmm0         # put result into xmm0 (register move)

.Lremainder:
    # n % 8 remaining
    mov %rdx, %rcx
    and $7, %rcx
    je .Ldone

.Lloop1:
    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jne .Lloop1

.Ldone:
    ret
