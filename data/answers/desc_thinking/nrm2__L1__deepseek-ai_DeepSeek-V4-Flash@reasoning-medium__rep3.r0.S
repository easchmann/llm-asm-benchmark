    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n (long), rsi = const double *x

    mov %rdi, %rax          # rax = n
    mov %rdi, %rcx          # rcx = n
    shr $2, %rcx            # rcx = n / 4  (number of 4-element vector chunks)

    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 (vector accumulator)

    test %rcx, %rcx
    jz .Ltail              # if fewer than 4 elements, skip vector loop

    xor %edx, %edx         # rdx = 0 (index into x, in elements)

.Lvector_loop:
    vmovupd (%rsi,%rdx,8), %ymm1   # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1     # square each
    vaddpd %ymm1, %ymm0, %ymm0     # accumulate
    add $4, %rdx                   # advance index by 4
    dec %rcx                       # decrement chunk counter
    jnz .Lvector_loop

    # Reduce 4 partial sums in ymm0 to a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits (2 doubles) -> xmm1
    vaddpd %xmm0, %xmm1, %xmm0      # pairwise add
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> sum in low double

.Ltail:
    # Handle remaining 0..3 elements
    mov %rax, %rcx          # rcx = n
    sub %rdx, %rcx          # rcx = n - processed = tail_count

.Ltail_loop:
    test %rcx, %rcx
    jz .Ldone
    vmovsd (%rsi,%rdx,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rdx
    dec %rcx
    jmp .Ltail_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
