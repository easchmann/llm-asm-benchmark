.text
.globl dot
dot:
    vxorpd %ymm0, %ymm0, %ymm0    # accumulator = 0
    mov %rdi, %rax
    shr $2, %rax                  # rax = n / 4
    xor %ecx, %ecx                # element index = 0
    test %rax, %rax
    je .Ltail

.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm1  # load 4 doubles from x
    vmovupd (%rdx,%rcx,8), %ymm2  # load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm1    # multiply
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate
    add $4, %rcx                  # advance index by 4
    dec %rax
    jnz .Lloop

    # reduce ymm0 to scalar (sum of 4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail:
    mov %rdi, %r8
    and $3, %r8                   # remainder = n % 4
    test %r8, %r8
    je .Ldone

.Lscalar:
    movsd (%rsi,%rcx,8), %xmm1    # load one double from x
    movsd (%rdx,%rcx,8), %xmm2    # load one double from y
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    dec %r8
    jnz .Lscalar

.Ldone:
    ret
