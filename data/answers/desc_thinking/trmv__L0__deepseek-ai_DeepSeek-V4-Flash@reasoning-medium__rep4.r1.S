    .text
    .globl trmv
    .type trmv, @function
trmv:
    pushq %r13
    pushq %r14
    movq %rdi, %r9
    xorl %r8d, %r8d

.Louter:
    cmpq %r9, %r8
    jge .Lend
    movq %r8, %rax
    imulq %r9, %rax
    shlq $3, %rax
    leaq (%rsi,%rax), %r10
    vxorpd %ymm0, %ymm0, %ymm0
    cmpq $3, %r8
    jl .Lscalar_init
    xorl %r13d, %r13d
    movq %r8, %r14
    subq $3, %r14

.Lvector:
    cmpq %r14, %r13
    jg .Lvector_done
    vmovupd (%r10,%r13,8), %ymm1
    vmovupd (%rdx,%r13,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %r13
    jmp .Lvector

.Lvector_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movq %r13, %r11
    jmp .Lscalar_loop

.Lscalar_init:
    xorl %r11d, %r11d

.Lscalar_loop:
    cmpq %r11, %r8
    jl .Lstore
    movsd (%r10,%r11,8), %xmm1
    movsd (%rdx,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    jmp .Lscalar_loop

.Lstore:
    movsd %xmm0, (%rcx,%r8,8)
    incq %r8
    jmp .Louter

.Lend:
    popq %r14
    popq %r13
    ret
    .size trmv, .-trmv
