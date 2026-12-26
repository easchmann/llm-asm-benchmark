.globl dot
dot:
    # x in %rdi, y in %rsi, n in %rdx
    vxorpd %xmm0, %xmm0, %xmm0  # scalar accumulator = 0

    # Process 4 doubles at a time (SSE2 fallback) for safety
    mov %rdx, %rcx              # rcx = n
    shr $2, %rcx                # rcx = n / 4
    je .Lremainder

    vxorpd %xmm1, %xmm1, %xmm1  # vector accumulator = 0

.Lloop4:
    movupd (%rdi), %xmm3
    movupd (%rsi), %xmm4
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm1
    add $32, %rdi
    add $32, %rsi
    dec %rcx
    jne .Lloop4

    # Horizontal sum of xmm1 into xmm0
    movapd %xmm1, %xmm2
    unpckhpd %xmm2, %xmm1
    addpd %xmm1, %xmm0

.Lremainder:
    # n % 4 remaining
    mov %rdx, %rcx
    and $3, %rcx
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
