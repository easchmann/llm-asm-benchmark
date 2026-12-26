    .text
    .globl cg
    .type cg, @function

# apply: rdi = src, rsi = dst (7-point Laplacian)
# uses r12=nx, r13=ny, r14=nz; clobbers rax,rcx,rdx,rsi,rdi,r8,r9,r11,xmm0,xmm7
.macro SUBLOOP
    xor %eax, %eax
1:
    movsd (%rsi,%rax), %xmm0
    subsd (%rcx,%rax), %xmm0
    movsd %xmm0, (%rsi,%rax)
    add $8, %rax
    cmp %rdx, %rax
    jb 1b
.endm

.Lapply:
    mov $6, %eax
    cvtsi2sd %eax, %xmm7
    lea (,%r14,8), %rdx          # row stride in bytes
    mov %r13, %r11
    imul %rdx, %r11              # plane stride in bytes
    xor %r8d, %r8d               # i
.Lai:
    xor %r9d, %r9d               # j
.Laj:
    xor %eax, %eax
.Lak:
    movsd (%rdi,%rax), %xmm0
    mulsd %xmm7, %xmm0
    test %rax, %rax
    jz .LskipL
    subsd -8(%rdi,%rax), %xmm0
.LskipL:
    lea 8(%rax), %rcx
    cmp %rdx, %rcx
    jae .LskipR
    subsd 8(%rdi,%rax), %xmm0
.LskipR:
    movsd %xmm0, (%rsi,%rax)
    mov %rcx, %rax
    cmp %rdx, %rax
    jb .Lak
    # i > 0
    test %r8, %r8
    jz .Ln1
    mov %rdi, %rcx
    sub %r11, %rcx
    SUBLOOP
.Ln1:
    # i < nx-1
    lea -1(%r12), %rax
    cmp %rax, %r8
    jae .Ln2
    lea (%rdi,%r11), %rcx
    SUBLOOP
.Ln2:
    # j > 0
    test %r9, %r9
    jz .Ln3
    mov %rdi, %rcx
    sub %rdx, %rcx
    SUBLOOP
.Ln3:
    # j < ny-1
    lea -1(%r13), %rax
    cmp %rax, %r9
    jae .Ln4
    lea (%rdi,%rdx), %rcx
    SUBLOOP
.Ln4:
    add %rdx, %rdi
    add %rdx, %rsi
    inc %r9
    cmp %r13, %r9
    jb .Laj
    inc %r8
    cmp %r12, %r8
    jb .Lai
    ret

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $40, %rsp
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    mov %r9, %rbp
    mov 96(%rsp), %rax
    mov %r12, %rcx
    imul %r13, %rcx
    imul %r14, %rcx
    mov %rcx, 24(%rsp)
    mov %rax, 0(%rsp)
    lea (%rax,%rcx,8), %rdx
    mov %rdx, 8(%rsp)
    lea (%rdx,%rcx,8), %rdx
    mov %rdx, 16(%rsp)

    mov %rbp, %rdi
    mov 16(%rsp), %rsi
    call .Lapply

    mov 0(%rsp), %rsi
    mov 8(%rsp), %rdi
    mov 16(%rsp), %rdx
    mov 24(%rsp), %rcx
    xor %eax, %eax
    xorpd %xmm1, %xmm1
.Linit:
    movsd (%rbx,%rax,8), %xmm0
    subsd (%rdx,%rax,8), %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    movsd %xmm0, (%rdi,%rax,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm1
    inc %rax
    cmp %rcx, %rax
    jb .Linit
    movsd %xmm1, 32(%rsp)

.Liter:
    test %r15, %r15
    jz .Ldone
    mov 8(%rsp), %rdi
    mov 16(%rsp), %rsi
    call .Lapply

    mov 8(%rsp), %rdi
    mov 16(%rsp), %rsi
    mov 24(%rsp), %rcx
    xor %eax, %eax
    xorpd %xmm1, %xmm1
.Ldot:
    movsd (%rdi,%rax,8), %xmm0
    mulsd (%rsi,%rax,8), %xmm0
    addsd %xmm0, %xmm1
    inc %rax
    cmp %rcx, %rax
    jb .Ldot
    movsd 32(%rsp), %xmm2
    divsd %xmm1, %xmm2            # alpha

    mov 0(%rsp), %rdx
    xor %eax, %eax
    xorpd %xmm3, %xmm3
.Lupd:
    movsd (%rdi,%rax,8), %xmm0
    mulsd %xmm2, %xmm0
    addsd (%rbp,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm2, %xmm0
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    inc %rax
    cmp %rcx, %rax
    jb .Lupd

    movsd 32(%rsp), %xmm4
    movapd %xmm3, %xmm5
    divsd %xmm4, %xmm5            # beta
    movsd %xmm3, 32(%rsp)
    xor %eax, %eax
.Lpl:
    movsd (%rdx,%rax,8), %xmm0
    movsd (%rdi,%rax,8), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jb .Lpl
    dec %r15
    jmp .Liter

.Ldone:
    movsd 32(%rsp), %xmm0
    add $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
