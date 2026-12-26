    .text
    .globl mm3
    .type mm3, @function

# helper: rdi=M, rsi=N, rdx=K, rcx=C(out MxN), r8=A(MxK), r9=B(KxN)
mm_helper:
    push %rbx
    push %r12
    push %r13
    xor %r10d, %r10d
    mov %rcx, %rbx
    mov %r8, %r13
.Li:
    cmp %rdi, %r10
    jge .Lend
    xor %eax, %eax
    xorpd %xmm1, %xmm1
.Lz:
    cmp %rsi, %rax
    jge .Lzd
    movsd %xmm1, (%rbx,%rax,8)
    inc %rax
    jmp .Lz
.Lzd:
    xor %r11d, %r11d
    mov %r9, %r12
.Lk:
    cmp %rdx, %r11
    jge .Lkd
    movsd (%r13,%r11,8), %xmm0
    xor %eax, %eax
.Lj:
    cmp %rsi, %rax
    jge .Ljd
    movsd (%r12,%rax,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd (%rbx,%rax,8), %xmm2
    movsd %xmm2, (%rbx,%rax,8)
    inc %rax
    jmp .Lj
.Ljd:
    lea (%r12,%rsi,8), %r12
    inc %r11
    jmp .Lk
.Lkd:
    lea (%rbx,%rsi,8), %rbx
    lea (%r13,%rdx,8), %r13
    inc %r10
    jmp .Li
.Lend:
    pop %r13
    pop %r12
    pop %rbx
    ret

mm3:
    push %r14
    push %r15
    push %rbp
    push %rbx
    push %r12
    push %r13
    # stack args: A 56, B 64, F 72, C 80, D 88, G 96
    mov %rdi, %r14        # ni
    mov %rsi, %r15        # nj
    mov %rcx, %rbp        # nl
    mov %r8, %rbx         # nm
    mov %r9, %r12         # E
    mov 72(%rsp), %r13    # F
    # E = A*B
    mov %r9, %rcx
    mov 56(%rsp), %r8
    mov 64(%rsp), %r9
    call mm_helper
    # F = C*D
    mov %r15, %rdi
    mov %rbp, %rsi
    mov %rbx, %rdx
    mov %r13, %rcx
    mov 80(%rsp), %r8
    mov 88(%rsp), %r9
    call mm_helper
    # G = E*F
    mov %r14, %rdi
    mov %rbp, %rsi
    mov %r15, %rdx
    mov 96(%rsp), %rcx
    mov %r12, %r8
    mov %r13, %r9
    call mm_helper
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    pop %r15
    pop %r14
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
