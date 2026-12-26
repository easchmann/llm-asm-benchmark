    .text
    .globl syrk
    .type syrk, @function
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
syrk:
    pushq %rbx
    pushq %r12
    movq %rcx, %rbx            # A base
    leaq (,%rsi,8), %r12       # bytes per A row
    xorl %r8d, %r8d            # i = 0
.Li_loop:
    xorl %r9d, %r9d            # j = 0
    movq %rbx, %r11            # A_j pointer
.Lj_loop:
    vxorpd %ymm2, %ymm2, %ymm2
    xorl %r10d, %r10d          # k = 0
.Lk_vec:
    leaq 4(%r10), %rax
    cmpq %rsi, %rax
    jg .Lk_vec_done
    vmovupd (%rcx,%r10,8), %ymm3
    vmovupd (%r11,%r10,8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    movq %rax, %r10
    jmp .Lk_vec
.Lk_vec_done:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
.Lk_tail:
    cmpq %rsi, %r10
    jge .Lk_done
    vmovsd (%rcx,%r10,8), %xmm3
    vmulsd (%r11,%r10,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %r10
    jmp .Lk_tail
.Lk_done:
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rdx,%r9,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%r9,8)
    addq %r12, %r11
    incq %r9
    cmpq %r8, %r9
    jle .Lj_loop
    addq %r12, %rcx
    leaq (%rdx,%rdi,8), %rdx
    incq %r8
    cmpq %rdi, %r8
    jl .Li_loop
    vzeroupper
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
