.globl dot
.type dot, @function
dot:
    # System V: rdi = n, rsi = x, rdx = y
    xorps %xmm0, %xmm0          # accumulator (scalar)

    # First handle the vectorized portion (n/8 * 8 elements)
    mov %rdi, %rcx              # rcx = n
    shr $3, %rcx                # rcx = n / 8 (number of full 8-element chunks)
    jz .Lscalar                 # if no chunks, go scalar

    vxorpd %ymm1, %ymm1, %ymm1  # ymm1 = accumulator for vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm2       # load 8 doubles from x
    vmovupd (%rdx), %ymm3       # load 8 doubles from y
    vmulpd %ymm3, %ymm2, %ymm2  # multiply
    vaddpd %ymm2, %ymm1, %ymm1  # accumulate
    add $64, %rsi               # advance x by 8 doubles
    add $64, %rdx               # advance y by 8 doubles
    dec %rcx
    jnz .Lvector_loop

    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0        # copy the low 128 bits (contains result)

    # Handle remaining elements (n % 8)
    mov %rdi, %rax
    and $7, %rax                # rax = n % 8
    jz .Ldone                   # no remainder, done

.Lscalar:
    # rcx = number of scalar elements left
    mov %rdi, %rcx
    and $7, %rcx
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
