.text
.globl atax
.type atax, @function

atax:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r13
    movq %rsi, %r14

    xorl %r12d, %r12d
.Ltmp_loop:
    cmpq %r13, %r12
    jge .Ltmp_done

    movq %r12, %rbx
    imulq %r14, %rbx
    leaq (%rdx,%rbx,8), %r15

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    movq %r14, %r10
    subq $8, %r10
    jl .Ltmp_scalar_check

    xorl %r11d, %r11d
.Ltmp_vec8:
    cmpq %r11, %r10
    jle .Ltmp_vec8_done
    vmovupd (%r15,%r11,8), %ymm2
    vmovupd (%rcx,%r11,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0

    vmovupd 32(%r15,%r11,8), %ymm2
    vmovupd 32(%rcx,%r11,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1

    addq $8, %r11
    jmp .Ltmp_vec8

.Ltmp_vec8_done:
    vaddpd %ymm0, %ymm1, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd %xmm1, %xmm2, %xmm0

    cmpq %r14, %r11
    jge .Ltmp_store

.Ltmp_rem:
    movsd (%r15,%r11,8), %xmm2
    movsd (%rcx,%r11,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r11
    cmpq %r14, %r11
    jl .Ltmp_rem
    jmp .Ltmp_store

.Ltmp_scalar_check:
    xorpd %xmm0, %xmm0
    xorl %r11d, %r11d
.Ltmp_scalar_loop:
    cmpq %r14, %r11
    jge .Ltmp_store
    movsd (%r15,%r11,8), %xmm2
    movsd (%rcx,%r11,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r11
    jmp .Ltmp_scalar_loop

.Ltmp_store:
    movq %r9, %rax
    movsd %xmm0, (%rax,%r12,8)
    incq %r12
    jmp .Ltmp_loop

.Ltmp_done:

    xorl %r12d, %r12d
.Ly_loop:
    cmpq %r14, %r12
    jge .Ly_done

    xorpd %xmm0, %xmm0
    xorl %r11d, %r11d
.Ly_inner:
    cmpq %r13, %r11
    jge .Ly_store

    movq %r11, %rbx
    imulq %r14, %rbx
    addq %r12, %rbx
    movsd (%rdx,%rbx,8), %xmm2
    movsd (%r9,%r11,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    incq %r11
    jmp .Ly_inner

.Ly_store:
    movq %r8, %rax
    movsd %xmm0, (%rax,%r12,8)
    incq %r12
    jmp .Ly_loop

.Ly_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
