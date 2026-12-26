    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # x86-64 System V: n in %rdi, x in %rsi
    # Returns double in %xmm0

    xorps %xmm0, %xmm0          # accumulator = 0.0
    test %rdi, %rdi
    jle .Ldone                  # if n <= 0, return 0

    # if n < 4, scalar path
    cmp $4, %rdi
    jl .Lscalar

    # process 4 doubles at a time with AVX
    vxorpd %ymm1, %ymm1, %ymm1 # vector accumulator = 0.0
    mov %rdi, %rax
    shr $2, %rax                # number of groups of 4
    shl $4, %rax                # byte offset for 4*8 per group
    xor %rdx, %rdx              # index

.Lloop4:
    vmovupd (%rsi,%rdx), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $32, %rdx
    dec %rax
    jnz .Lloop4

    # horizontal sum of the vector
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    vunpckhpd %ymm1, %ymm1, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    # move low 64-bit to scalar
    vmovsd %xmm1, %xmm0

    # handle remainder
    mov %rdi, %rcx
    and $3, %rcx                # remainder count
    test %rcx, %rcx
    jz .Ldone
    mov %rdi, %rax
    sub %rcx, %rax              # index for remainder start
    shl $3, %rax                # byte offset

.Lscalar:
    # scalar loop for remaining elements (or entire if n<4)
    vxorpd %xmm1, %xmm1, %xmm1
    mov %rdi, %rcx
    mov %rsi, %r8
    mov %rdi, %rax              # loop counter
    xor %r9, %r9                # index
.Lloop1:
    vmovsd (%r8,%r9,8), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc %r9
    dec %rax
    jnz .Lloop1
    vmovsd %xmm1, %xmm0

.Ldone:
    # now %xmm0 = sum of squares
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
