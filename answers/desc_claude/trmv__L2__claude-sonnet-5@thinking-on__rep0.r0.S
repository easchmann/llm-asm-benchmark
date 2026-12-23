.text
.globl trmv
.type trmv,@function
trmv:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r8      # n
    movq %rsi, %r9      # row pointer, starts at L
    movq %rdx, %r10     # x
    movq %rcx, %r11     # y

    movq %r8, %r13
    shlq $3, %r13       # r13 = n*8 (row stride in bytes)

    xorq %r12, %r12     # i = 0

.Lrow_loop:
    cmpq %r8, %r12
    jge .Ldone

    leaq 1(%r12), %r14  # len = i+1
    movq %r14, %r15
    andq $-4, %r15      # vec_len = len rounded down to multiple of 4

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax

.Lvec_loop:
    cmpq %r15, %rax
    jge .Lvec_tail
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %rax
    jmp .Lvec_loop

.Lvec_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm4      # scalar accumulator in low double

.Lscalar_loop:
    cmpq %r14, %rax
    jge .Lscalar_done
    movsd (%r9,%rax,8), %xmm5
    movsd (%r10,%rax,8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    incq %rax
    jmp .Lscalar_loop

.Lscalar_done:
    movsd %xmm4, (%r11,%r12,8)

    addq %r13, %r9
    incq %r12
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
