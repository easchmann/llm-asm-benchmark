    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq 56(%rsp), %rbx        # B
    movq 64(%rsp), %rbp        # C
    movq 72(%rsp), %r12        # D

    # ---- phase 1: tmp = alpha*A*B ----
    leaq (,%rsi,8), %r15       # stride of B rows
    xorl %r10d, %r10d
.P1i:
    cmpq %rdi, %r10
    jge .P1done
    xorl %r11d, %r11d
.P1j:
    cmpq %rsi, %r11
    jge .P1jend
    leaq (%rbx,%r11,8), %r14
    xorpd %xmm2, %xmm2
    xorl %eax, %eax
.P1k:
    cmpq %rdx, %rax
    jge .P1kend
    movsd (%r9,%rax,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd (%r14), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq %r15, %r14
    incq %rax
    jmp .P1k
.P1kend:
    movsd %xmm2, (%r8)
    addq $8, %r8
    incq %r11
    jmp .P1j
.P1jend:
    leaq (%r9,%rdx,8), %r9
    incq %r10
    jmp .P1i
.P1done:
    # reset r8 to tmp base
    movq %rdi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    subq %rax, %r8

    # ---- phase 2: D = beta*D + tmp*C ----
    leaq (,%rcx,8), %r15       # stride of C rows
    xorl %r10d, %r10d
.P2i:
    cmpq %rdi, %r10
    jge .done
    xorl %r11d, %r11d
.P2j:
    cmpq %rcx, %r11
    jge .P2jend
    leaq (%rbp,%r11,8), %r14
    movsd (%r12), %xmm2
    mulsd %xmm1, %xmm2
    xorl %eax, %eax
.P2k:
    cmpq %rsi, %rax
    jge .P2kend
    movsd (%r8,%rax,8), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    addq %r15, %r14
    incq %rax
    jmp .P2k
.P2kend:
    movsd %xmm2, (%r12)
    addq $8, %r12
    incq %r11
    jmp .P2j
.P2jend:
    leaq (%r8,%rsi,8), %r8
    incq %r10
    jmp .P2i
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
