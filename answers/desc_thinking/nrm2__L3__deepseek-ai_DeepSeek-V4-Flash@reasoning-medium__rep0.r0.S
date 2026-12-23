.text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    mov %rdi, %rcx          # save remainder = n % 4
    and $3, %ecx
    shr $2, %rdi            # rdi = n / 4
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    test %rdi, %rdi
    jz .Lhandle_rem

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rsi
    dec %rdi
    jnz .Lvec_loop

.Lhandle_rem:
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # total sum in xmm0[0]

    # process remaining elements (0..3)
    test %rcx, %rcx
    jz .Ldone
.Lrem_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    dec %rcx
    jnz .Lrem_loop

.Ldone:
    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret
.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
