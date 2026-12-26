    .text
    .globl prefix_sum

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # If n < 4, scalar
    cmp $4, %rdi
    jl .Lscalar

    # Vectorized loop
    xor %ecx, %ecx                  # i = 0
    vpxor %ymm0, %ymm0, %ymm0       # running sum = 0
    mov %rdi, %r8
    shr $2, %r8                     # chunks
    jz .Lscalar_tail

.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm1    # load a[i..i+3]
    # Add previous running sum to first
    vpermq $0x00, %ymm0, %ymm2      # broadcast previous sum (all 4 lanes)
    vpaddq %ymm2, %ymm1, %ymm1      # ymm1[0] = prev + a[i], others prev + a[j]
    # Compute prefix sums within the 4
    vpermq $0x39, %ymm1, %ymm3      # shifted right by 1 lane: [1,2,3,0]
    vpaddq %ymm1, %ymm3, %ymm4      # ymm4[1] = ymm1[0]+ymm1[1], ymm4[2] = ymm1[1]+ymm1[2], ...
    vpermq $0x0e, %ymm4, %ymm5      # shifted right by 2 lanes
    vpaddq %ymm4, %ymm5, %ymm6      # ymm6[2] = ymm4[1]+ymm4[2], ymm6[3] = ymm4[2]+ymm4[3]
    vpermq $0x00, %ymm6, %ymm7      # shifted right by 3 lanes
    vpaddq %ymm6, %ymm7, %ymm8      # ymm8[3] = ymm6[2]+ymm6[3]
    # ymm8 contains prefix sums: [s0, s0+s1, s0+s1+s2, s0+s1+s2+s3]
    vmovdqu %ymm8, (%rdx,%rcx,8)
    # Update running sum = last element
    vpermq $0xff, %ymm8, %ymm0
    add $4, %rcx
    dec %r8
    jnz .Lvec

.Lscalar_tail:
    # Remaining elements
    mov %rdi, %r9
    and $3, %r9
    jz .Ldone
    # vmovq to get running sum scalar
    vmovq %xmm0, %rax
    mov %rcx, %r10                 # current index

.Ltail:
    mov (%rsi,%r10,8), %r11
    add %r11, %rax
    mov %rax, (%rdx,%r10,8)
    inc %r10
    dec %r9
    jnz .Ltail
    jmp .Ldone

.Lscalar:
    # n < 4, plain scalar
    xor %ecx, %ecx
    xor %eax, %eax
.Lscalar_loop:
    mov (%rsi,%rcx,8), %r11
    add %r11, %rax
    mov %rax, (%rdx,%rcx,8)
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
