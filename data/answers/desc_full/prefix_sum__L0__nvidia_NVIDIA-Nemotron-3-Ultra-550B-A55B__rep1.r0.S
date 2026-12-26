.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments: rdi = n, rsi = a, rdx = out
    mov %rdi, %rcx          # rcx = n
    xor %rax, %rax          # rax = running_total = 0
    vpxor %ymm15, %ymm15, %ymm15  # ymm15 = 0

    test %rcx, %rcx
    jz .Ldone               # n >= 1 per spec, but handle gracefully

.Lvector_loop:
    cmp $4, %rcx
    jl .Lscalar_loop

    # Load 4 elements from a
    vmovdqu (%rsi), %ymm0

    # Compute inclusive prefix sum within the vector
    vpsrldq $8, %ymm0, %ymm1      # ymm1 = ymm0 shifted right by 8 bytes within lanes
    vpaddq %ymm1, %ymm0, %ymm0    # ymm0 = [a0, a0+a1, a2, a2+a3]

    vpermq $0x55, %ymm0, %ymm1    # ymm1 = broadcast element 1 (a0+a1) to all lanes
    vperm2i128 $0x30, %ymm15, %ymm1, %ymm2  # ymm2 = [0, 0, a0+a1, a0+a1]
    vpaddq %ymm2, %ymm0, %ymm0    # ymm0 = [a0, a0+a1, a2+a0+a1, a2+a3+a0+a1]

    # Add running total
    vpbroadcastq %rax, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    # Store to out
    vmovdqu %ymm0, (%rdx)

    # Update running total with last element (index 3)
    vpextrq $3, %ymm0, %rax

    # Advance pointers
    add $32, %rsi
    add $32, %rdx
    sub $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    test %rcx, %rcx
    jz .Ldone
    mov (%rsi), %r8
    add %r8, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
