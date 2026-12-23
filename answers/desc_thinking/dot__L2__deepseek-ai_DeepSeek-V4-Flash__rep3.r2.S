.globl dot
.type dot, @function
dot:
    # System V: rdi = n, rsi = x, rdx = y
    xorps %xmm0, %xmm0          # scalar accumulator (will hold final result)

    # Process 8 elements at a time using AVX
    mov %rdi, %rcx
    shr $3, %rcx                # rcx = n / 8
    jz .Lscalar                 # no full chunks, go to scalar

    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator

.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $64, %rsi
    add $64, %rdx
    dec %rcx
    jnz .Lvector_loop

    # Reduce ymm1 to a single double in xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1      # xmm1 = low half + high half (two doubles)
    # Now xmm1 contains [a+b, c+d] in two doubles
    movapd %xmm1, %xmm2
    unpckhpd %xmm1, %xmm2           # xmm2 = [c+d, ?]
    addsd %xmm2, %xmm1              # xmm1[0] = a+b+c+d
    movsd %xmm1, %xmm0              # copy to scalar accumulator

    # Handle remainder (n % 8)
    mov %rdi, %rax
    and $7, %rax
    jz .Ldone

.Lscalar:
    mov %rax, %rcx                  # rcx = remainder count
    test %rcx, %rcx
    jz .Ldone
.Lscalar_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Lscalar_loop

.Ldone:
    ret
.size dot, .-dot
