    .text
    .globl dot
# double dot(long n, const double *x, const double *y)
# n is at least 1
dot:
    mov %rdi, %rcx            # rcx = n
    xor %eax, %eax            # i = 0
    shr $2, %rcx              # rcx = n / 4
    je .Lscalar_branch        # if n < 4, scalar only

    # Vector loop: process 4 doubles at a time
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1  # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2  # load y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $4, %rax
    dec     %rcx
    jne     .Lvector_loop

    # Reduce ymm0 (4 doubles) to a single double in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd       %xmm1, %xmm0, %xmm0 # add low + high (two doubles)
    movhlps      %xmm0, %xmm1        # high double -> low of xmm1
    addsd        %xmm1, %xmm0        # low double = a + b

    # Compute remainder count = n - i (i = %rax)
    mov %rdi, %rcx
    sub %rax, %rcx
    je .Ldone                 # no remainder, done

    # If remainder > 0, fall through to scalar loop
    jmp .Lscalar_loop

.Lscalar_branch:
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    xor %eax, %eax               # i = 0
    mov %rdi, %rcx               # rcx = n

.Lscalar_loop:
    test %rcx, %rcx
    jle .Ldone
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    ret
