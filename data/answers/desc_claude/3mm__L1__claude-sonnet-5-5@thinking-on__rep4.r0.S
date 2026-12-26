    .text
    .globl mm3
    .type mm3, @function

# MM: out[n x p] = X[n x m] * Y[m x p]
# rdi=n rsi=p rdx=m rcx=out r8=X r9=Y
.macro MM
    xor %r10, %r10
.Li\@:
    cmp %r10, %rdi
    jle .Ldone\@
    mov %r10, %rax
    imul %rsi, %rax
    lea (%rcx,%rax,8), %r11
    xor %rax, %rax
.Lz\@:
    cmp %rsi, %rax
    jge .Lzd\@
    movq $0, (%r11,%rax,8)
    inc %rax
    jmp .Lz\@
.Lzd\@:
    mov %r10, %r12
    imul %rdx, %r12
    lea (%r8,%r12,8), %r12
    xor %rbx, %rbx
.Lk\@:
    cmp %rbx, %rdx
    jle .Lnexti\@
    vbroadcastsd (%r12,%rbx,8), %ymm1
    mov %rbx, %r13
    imul %rsi, %r13
    lea (%r9,%r13,8), %r13
    xor %rax, %rax
.Lj4\@:
    lea 4(%rax), %r14
    cmp %rsi, %r14
    jg .Ltail\@
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%r11,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    add $4, %rax
    jmp .Lj4\@
.Ltail\@:
    cmp %rsi, %rax
    jge .Lnextk\@
    vmovsd (%r13,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r11,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    inc %rax
    jmp .Ltail\@
.Lnextk\@:
    inc %rbx
    jmp .Lk\@
.Lnexti\@:
    inc %r10
    jmp .Li\@
.Ldone\@:
.endm

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $96, %rsp
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8, 32(%rsp)
    mov %r9, 40(%rsp)          # E
    mov 136(%rsp), %rax
    mov %rax, 48(%rsp)         # A
    mov 144(%rsp), %rax
    mov %rax, 56(%rsp)         # B
    mov 152(%rsp), %rax
    mov %rax, 64(%rsp)         # F
    mov 160(%rsp), %rax
    mov %rax, 72(%rsp)         # C
    mov 168(%rsp), %rax
    mov %rax, 80(%rsp)         # D
    mov 176(%rsp), %rax
    mov %rax, 88(%rsp)         # G

    # E = A*B
    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    mov 16(%rsp), %rdx
    mov 40(%rsp), %rcx
    mov 48(%rsp), %r8
    mov 56(%rsp), %r9
    MM

    # F = C*D
    mov 8(%rsp), %rdi
    mov 24(%rsp), %rsi
    mov 32(%rsp), %rdx
    mov 64(%rsp), %rcx
    mov 72(%rsp), %r8
    mov 80(%rsp), %r9
    MM

    # G = E*F
    mov 0(%rsp), %rdi
    mov 24(%rsp), %rsi
    mov 8(%rsp), %rdx
    mov 88(%rsp), %rcx
    mov 40(%rsp), %r8
    mov 64(%rsp), %r9
    MM

    vzeroupper
    add $96, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
