    .text
    .globl lu
    .type lu, @function
lu:
    push %rbx
    push %r12
    push %r13
    xorl %r9d, %r9d              # info
    xorl %r8d, %r8d              # k
    lea (,%rdi,8), %r10          # row stride in bytes
    mov %rsi, %r11               # pointer to row k
    pcmpeqd %xmm7, %xmm7
    psrlq $1, %xmm7              # abs mask
.Lk:
    cmp %rdi, %r8
    jge .Ldone
    lea (%r11,%r8,8), %r12       # &A[k][k]
    movsd (%r12), %xmm0
    andpd %xmm7, %xmm0
    mov %r8, %rcx                # p = k
    lea 1(%r8), %rbx             # i = k+1
    add %r10, %r12               # &A[i][k]
.Lps:
    cmp %rdi, %rbx
    jge .Lpdone
    movsd (%r12), %xmm1
    andpd %xmm7, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lskip
    movapd %xmm1, %xmm0
    mov %rbx, %rcx
.Lskip:
    inc %rbx
    add %r10, %r12
    jmp .Lps
.Lpdone:
    mov %rcx, (%rdx,%r8,8)
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne .Lnz
    jp .Lnz
    test %r9, %r9
    jnz .Lnext
    lea 1(%r8), %r9
    jmp .Lnext
.Lnz:
    cmp %r8, %rcx
    je .Lnoswap
    mov %r10, %r12
    imul %rcx, %r12
    add %rsi, %r12               # row p pointer
    xor %ebx, %ebx
.Lsw:
    cmp %rdi, %rbx
    jge .Lnoswap
    movsd (%r11,%rbx,8), %xmm1
    movsd (%r12,%rbx,8), %xmm2
    movsd %xmm2, (%r11,%rbx,8)
    movsd %xmm1, (%r12,%rbx,8)
    inc %rbx
    jmp .Lsw
.Lnoswap:
    movsd (%r11,%r8,8), %xmm3    # pivot
    lea 1(%r8), %r13             # i
    lea (%r11,%r10), %r12        # row i pointer
.Li:
    cmp %rdi, %r13
    jge .Lnext
    movsd (%r12,%r8,8), %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, (%r12,%r8,8)
    vbroadcastsd %xmm1, %ymm1
    lea 1(%r8), %rbx             # j
.Lvec:
    lea 4(%rbx), %rax
    cmp %rdi, %rax
    jg .Ltail
    vmovupd (%r11,%rbx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r12,%rbx,8), %ymm4
    vsubpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rbx,8)
    add $4, %rbx
    jmp .Lvec
.Ltail:
    cmp %rdi, %rbx
    jge .Lrowdone
    vmovsd (%r11,%rbx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%r12,%rbx,8), %xmm4
    vsubsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r12,%rbx,8)
    inc %rbx
    jmp .Ltail
.Lrowdone:
    add %r10, %r12
    inc %r13
    jmp .Li
.Lnext:
    inc %r8
    add %r10, %r11
    jmp .Lk
.Ldone:
    mov %r9, %rax
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
