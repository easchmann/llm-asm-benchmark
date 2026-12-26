.globl nrm2
.text
nrm2:
    # rdi = n, rsi = x
    xorpd %xmm0, %xmm0          # sum = 0

    # Handle elements in groups of 4 using SSE2
    mov %rdi, %rcx
    shr $2, %rcx                # number of 4-element blocks
    test %rcx, %rcx
    jz .Lscalar_start

    xor %eax, %eax              # i = 0
.Lloop4:
    movupd (%rsi,%rax,8), %xmm1
    mulpd %xmm1, %xmm1
    addpd %xmm1, %xmm0
    add $4, %rax
    dec %rcx
    jnz .Lloop4

    # Advance pointer to remaining
    lea (%rsi,%rax,8), %rsi
    mov %rdi, %rcx
    and $3, %rcx
    jmp .Lscalar_loop

.Lscalar_start:
    # n < 4
    mov %rdi, %rcx
    # rsi already correct

.Lscalar_loop:
    test %rcx, %rcx
    jz .Ldone
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    # Combine the two lanes of xmm0 (low and high)
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1      # xmm1 = [high, high]
    addsd %xmm1, %xmm0         # sum = low + high
    sqrtsd %xmm0, %xmm0
    ret
