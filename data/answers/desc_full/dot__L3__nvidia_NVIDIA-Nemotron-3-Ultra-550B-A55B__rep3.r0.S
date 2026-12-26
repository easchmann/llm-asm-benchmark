.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Return sum in xmm0

    mov     %rdi, %rcx            # copy n
    and     $3, %rcx              # rcx = n % 4 (remainder)
    shr     $2, %rdi              # rdi = n / 4 (vector iterations)

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0

    test    %rdi, %rdi
    jz      .Lsum_vector

.Lvector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x
    vmovupd (%rdx), %ymm2         # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $32, %rsi             # advance x by 32 bytes
    add     $32, %rdx             # advance y by 32 bytes
    dec     %rdi
    jnz     .Lvector_loop

.Lsum_vector:
    # horizontal sum of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1 # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0   # add low and high
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of all 4

    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1         # load x[i]
    mulsd   (%rdx), %xmm1         # multiply by y[i]
    addsd   %xmm1, %xmm0          # accumulate into xmm0[0]
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret
.size dot, .-dot
