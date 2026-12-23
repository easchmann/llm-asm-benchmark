    .text
    .globl mm3
    .type mm3, @function

# internal helper: out[m x n] = A[m x k] * B[k x n]
# rdi=m, rsi=n, rdx=k, rcx=out, r8=A, r9=B
# clobbers rax, rdi, rcx, r8, r10, r11, xmm0-2
mm3_helper:
    movq %r9, %r9
.Lrow:
    test %rdi, %rdi
    jz .Lret
    xorl %eax, %eax
    xorpd %xmm1, %xmm1
.Lz:
    cmp %rax, %rsi
    jle .Lzdone
    movsd %xmm1, (%rcx,%rax,8)
    inc %rax
    jmp .Lz
.Lzdone:
    xor %r10, %r10
    mov %r9, %r11
.Lk:
    cmp %r10, %rdx
    jle .Lnextrow
    movsd (%r8,%r10,8), %xmm0
    xorl %eax, %eax
.Lj:
    cmp %rax, %rsi
    jle .Lnextk
    movsd (%r11,%rax,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd (%rcx,%rax,8), %xmm2
    movsd %xmm2, (%rcx,%rax,8)
    inc %rax
    jmp .Lj
.Lnextk:
    lea (%r11,%rsi,8), %r11
    inc %r10
    jmp .Lk
.Lnextrow:
    lea (%rcx,%rsi,8), %rcx
    lea (%r8,%rdx,8), %r8
    dec %rdi
    jmp .Lrow
.Lret:
    ret

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %rbx          # ni
    mov %rsi, %r12          # nj
    mov %rcx, %r13          # nl
    mov %r9, %r14           # E
    mov %r8, %rbp           # nm
    mov 72(%rsp), %r15      # F

    # E = A*B
    mov %rbx, %rdi
    mov %r12, %rsi
    # rdx = nk already
    mov %r14, %rcx
    mov 56(%rsp), %r8
    mov 64(%rsp), %r9
    call mm3_helper

    # F = C*D
    mov %r12, %rdi
    mov %r13, %rsi
    mov %rbp, %rdx
    mov %r15, %rcx
    mov 80(%rsp), %r8
    mov 88(%rsp), %r9
    call mm3_helper

    # G = E*F
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r12, %rdx
    mov 96(%rsp), %rcx
    mov %r14, %r8
    mov %r15, %r9
    call mm3_helper

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
