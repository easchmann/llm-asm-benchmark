.att_syntax prefix
.globl spark_rkupdate

spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r8
    movq %rsi, %r9
    movq %rdx, %r10
    movq %rcx, %r11
    
    divsd %xmm1, %xmm0
    
    movsd %xmm2, 0(%rsp)
    movsd %xmm3, 8(%rsp)
    movsd %xmm4, 16(%rsp)
    movsd %xmm0, 24(%rsp)
    movsd %xmm5, 32(%rsp)
    movsd %xmm6, 40(%rsp)
    
    xorq %r12, %r12
    
.loop_i:
    cmpq %r8, %r12
    jge .done
    
    movq %r12, %rax
    imulq $6, %rax
    movq %r12, %rbx
    imulq $5, %rbx
    
    movq %r9, %r13
    addq %rax, %r13
    
    movq %r10, %r14
    addq %rax, %r14
    
    movq %r11, %r15
    addq %rbx, %r15
    
    movsd (%r13), %xmm7
    movsd 8(%r13), %xmm8
    movsd 16(%r13), %xmm9
    movsd 24(%r13), %xmm10
    movsd 32(%r13), %xmm11
    
    movsd %xmm7, 48(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 56(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 64(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 72(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 80(%rsp)
    
    movsd (%r14), %xmm7
    movsd 8(%r14), %xmm8
    movsd 16(%r14), %xmm9
    movsd 24(%r14), %xmm10
    movsd 32(%r14), %xmm11
    
    movsd %xmm7, 88(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 96(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 104(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 112(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 120(%rsp)
    
    movsd 0(%rsp), %xmm6
    movsd 8(%rsp), %xmm7
    movsd 16(%rsp), %xmm8
    movsd 24(%rsp), %xmm13
    
    xorl %ecx, %ecx
    
.loop_v:
    cmpl $5, %ecx
    jge .end_loop_v
    
    movq %rcx, %rax
    movsd (%r15, %rax, 8), %xmm9
    
    movq %rcx, %rax
    addq $5, %rax
    movsd (%r11, %rax, 8), %xmm10
    
    subsd %xmm9, %xmm10
    mulsd %xmm13, %xmm10
    
    movq %rcx, %rax
    movsd 48(%rsp, %rax, 8), %xmm11
    movsd 88(%rsp, %rax, 8), %xmm12
    
    movsd %xmm6, %xmm9
    mulsd %xmm11, %xmm9
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm9
    
    pxor %xmm14, %xmm14
    subsd %xmm10, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm14, %xmm9
    
    movq %rcx, %rax
    movsd %xmm9, 128(%rsp, %rax, 8)
    
    incl %ecx
    jmp .loop_v
    
.end_loop_v:
    
    movsd 128(%rsp), %xmm9
    movsd 32(%rsp), %xmm10
    
    comisd %xmm10, %xmm9
    ja .rho_u0
    movsd %xmm10, %xmm9
.rho_u0:
    movsd %xmm9, 168(%rsp)
    
    movsd 136(%rsp), %xmm11
    movsd 144(%rsp), %xmm12
    movsd 152(%rsp), %xmm13
    movsd 160(%rsp), %xmm14
    
    divsd %xmm9, %xmm11
    divsd %xmm9, %xmm12
    divsd %xmm9, %xmm13
    
    movsd %xmm11, 176(%rsp)
    movsd %xmm12, 184(%rsp)
    movsd %xmm13, 192(%rsp)
    
    divsd %xmm9, %xmm14
    
    movsd 40(%rsp), %xmm15
    comisd %xmm14, %xmm15
    jbe .e_done
    movsd %xmm15, %xmm14
.e_done:
    movsd %xmm14, 200(%rsp)
    
    movsd 176(%rsp), %xmm11
    movsd 184(%rsp), %xmm12
    movsd 192(%rsp), %xmm13
    
    mulsd %xmm11, %xmm11
    mulsd %xmm12, %xmm12
    mulsd %xmm13, %xmm13
    
    addsd %xmm12, %xmm11
    addsd %xmm13, %xmm11
    
    movsd 200(%rsp), %xmm14
    
    movsd .LC0(%rip), %xmm12
    mulsd %xmm12, %xmm11
    subsd %xmm11, %xmm14
    
    comisd %xmm14, %xmm15
    jbe .ei_done
    movsd %xmm15, %xmm14
.ei_done:
    
    movsd 168(%rsp), %xmm9
    movsd 176(%rsp), %xmm11
    movsd 184(%rsp), %xmm12
    movsd 192(%rsp), %xmm13
    movsd 200(%rsp), %xmm10
    
    movsd %xmm9, (%r14)
    movsd %xmm11, 8(%r14)
    movsd %xmm12, 16(%r14)
    movsd %xmm13, 24(%r14)
    movsd %xmm10, 32(%r14)
    movsd %xmm14, 40(%r14)
    
    incq %r12
    jmp .loop_i
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    leave
    ret

.section .rodata
.LC0:
    .double 0.5
