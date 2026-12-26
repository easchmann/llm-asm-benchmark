.text
.globl dot
.type dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
dot:
    push %rbp
    mov %rsp, %rbp

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    vxorpd %ymm4, %ymm4, %ymm4   # alternate accumulator (not needed here)

    # Process 4 at a time
    mov %rdi, %r8
    shr $2, %r8            # r8 = n / 4
    test %r8, %r8
    jz .Lscalar_only       # if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    add $32, %rsi
    add $32, %rdx
    dec %r8
    jnz .Lvector_loop

    # Reduce ymm0 to xmm0 (S_0 = lane0+lane2, S_1 = lane1+lane3)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   # now xmm0 = [a0, a1] where a0 = sum(lines 0,2), a1 = sum(lines 1,3)
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0 = [a0+a1, a0+a1]

    # Handle remainder (n % 4)
    mov %rdi, %r8
    and $3, %r8            # r8 = n % 4
    test %r8, %r8
    jz .Ldone

.Lscalar_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %r8
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    mov %rbp, %rsp
    pop %rbp
    ret

.Lscalar_only:
    # n < 4, just do scalar loop
    mov %rdi, %r8
    xor %eax, %eax
.Lscalar_loop_0:
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %r8, %rax
    jl .Lscalar_loop_0

    vzeroupper
    mov %rbp, %rsp
    pop %rbp
    ret

.size dot, .-dot
.section .note.GNU-stack,"",@progbits
