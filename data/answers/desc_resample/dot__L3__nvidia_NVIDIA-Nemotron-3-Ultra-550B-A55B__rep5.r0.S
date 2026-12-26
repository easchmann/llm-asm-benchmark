.section .text
.global dot
.type dot, @function

dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Return: xmm0 = double (dot product)

    # Vector accumulator (4 doubles per ymm)
    vxorpd   %ymm0, %ymm0, %ymm0        # ymm0 = 0

    # Compute number of full vectors (n / 4)
    mov      %rdi, %rcx                 # rcx = n
    shr      $2, %rcx                   # rcx = n / 4
    test     %rcx, %rcx
    jz       .Lremainder                # no full vectors

.Lvector_loop:
    vmovupd  (%rsi), %ymm1              # load 4 doubles from x
    vmovupd  (%rdx), %ymm2              # load 4 doubles from y
    vmulpd   %ymm2, %ymm1, %ymm1        # ymm1 = x * y
    vaddpd   %ymm1, %ymm0, %ymm0        # accumulate
    add      $32, %rsi                  # advance x by 4*8
    add      $32, %rdx                  # advance y by 4*8
    dec      %rcx
    jnz      .Lvector_loop

    # Reduce ymm0 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = high 128 bits of ymm0
    vaddpd   %xmm1, %xmm0, %xmm0        # add high to low
    vhaddpd  %xmm0, %xmm0, %xmm0        # horizontal add: xmm0[0] += xmm0[1]

.Lremainder:
    # Handle remaining elements (n % 4)
    and      $3, %rdi                   # rdi = n % 4
    test     %rdi, %rdi
    jz       .Ldone

    mov      %rdi, %rcx                 # rcx = remainder count
.Lscalar_loop:
    vmovsd   (%rsi), %xmm1              # load x[i]
    vmulsd   (%rdx), %xmm1, %xmm1       # xmm1 = x[i] * y[i]
    vaddsd   %xmm1, %xmm0, %xmm0        # accumulate scalar
    add      $8, %rsi
    add      $8, %rdx
    dec      %rcx
    jnz      .Lscalar_loop

.Ldone:
    ret
