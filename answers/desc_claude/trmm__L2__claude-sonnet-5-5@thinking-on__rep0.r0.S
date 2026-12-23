    .text
    .globl trmm
    .type trmm, @function
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
trmm:
    push %rbx
    push %r12
    push %r13
    vbroadcastsd %xmm0, %ymm0
    lea (,%rsi,8), %rax        # row bytes of B
    lea (,%rdi,8), %rbx        # row bytes of A
    xor %r8d, %r8d             # i
    mov %rcx, %r11             # row i of B
    mov %rdx, %r12             # &A[0*m+i]
.Li:
    cmp %rdi, %r8
    jge .Ldone
    lea (%r12,%rbx), %r13      # &A[(i+1)*m+i]
    lea 1(%r8), %r9            # k
    lea (%r11,%rax), %r10      # row k of B
.Lk:
    cmp %rdi, %r9
    jge .Lscale
    vbroadcastsd (%r13), %ymm1
    xor %edx, %edx
.Lkv:
    lea 4(%rdx), %rcx
    cmp %rsi, %rcx
    jg .Lkt
    vmovupd (%r10,%rdx,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd (%r11,%rdx,8), %ymm3, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)
    mov %rcx, %rdx
    jmp .Lkv
.Lkt:
    cmp %rsi, %rdx
    jge .Lknext
    vmovsd (%r10,%rdx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd (%r11,%rdx,8), %xmm3, %xmm2
    vmovsd %xmm2, (%r11,%rdx,8)
    inc %rdx
    jmp .Lkt
.Lknext:
    add %rbx, %r13
    add %rax, %r10
    inc %r9
    jmp .Lk
.Lscale:
    xor %edx, %edx
.Lsv:
    lea 4(%rdx), %rcx
    cmp %rsi, %rcx
    jg .Lst
    vmulpd (%r11,%rdx,8), %ymm0, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)
    mov %rcx, %rdx
    jmp .Lsv
.Lst:
    cmp %rsi, %rdx
    jge .Linext
    vmulsd (%r11,%rdx,8), %xmm0, %xmm2
    vmovsd %xmm2, (%r11,%rdx,8)
    inc %rdx
    jmp .Lst
.Linext:
    inc %r8
    add %rax, %r11
    add $8, %r12
    jmp .Li
.Ldone:
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
