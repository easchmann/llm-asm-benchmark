    .text
    .globl cg
    .type cg, @function
# Stack frame offsets (after prologue):
#  0 nx, 8 ny, 16 nz, 24 iters, 32 b, 40 x, 48 r, 56 p, 64 q, 72 n, 80 rr, 88 scalar
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $104, %rsp
    mov 160(%rsp), %rax          # work
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8, 32(%rsp)
    mov %r9, 40(%rsp)
    mov %rdi, %rcx
    imul %rsi, %rcx
    imul %rdx, %rcx              # n
    mov %rcx, 72(%rsp)
    mov %rax, 48(%rsp)           # r
    lea (%rax,%rcx,8), %rdx
    mov %rdx, 56(%rsp)           # p
    lea (%rdx,%rcx,8), %rdx
    mov %rdx, 64(%rsp)           # q

    # q = A x
    mov 40(%rsp), %rdi
    mov 64(%rsp), %rsi
    call .Lapply

    # r = b - q ; p = r
    mov 32(%rsp), %rdi
    mov 64(%rsp), %rsi
    mov 48(%rsp), %r8
    mov 56(%rsp), %r9
    mov 72(%rsp), %rcx
    xor %eax, %eax
1:
    cmp %rcx, %rax
    jge 2f
    movsd (%rdi,%rax,8), %xmm0
    subsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%r8,%rax,8)
    movsd %xmm0, (%r9,%rax,8)
    inc %rax
    jmp 1b
2:
    mov 48(%rsp), %rdi
    mov 48(%rsp), %rsi
    mov 72(%rsp), %rcx
    call .Ldot
    movsd %xmm0, 80(%rsp)

.Liter:
    cmpq $0, 24(%rsp)
    jle .Ldone
    decq 24(%rsp)

    mov 56(%rsp), %rdi
    mov 64(%rsp), %rsi
    call .Lapply

    mov 56(%rsp), %rdi
    mov 64(%rsp), %rsi
    mov 72(%rsp), %rcx
    call .Ldot
    movsd 80(%rsp), %xmm1
    divsd %xmm0, %xmm1           # alpha = rr / pq
    movsd %xmm1, 88(%rsp)

    # x += alpha p ; r -= alpha q
    mov 40(%rsp), %rdi
    mov 56(%rsp), %rsi
    mov 48(%rsp), %r8
    mov 64(%rsp), %r9
    mov 72(%rsp), %rcx
    xor %eax, %eax
3:
    cmp %rcx, %rax
    jge 4f
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm1, %xmm0
    addsd (%rdi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    movsd (%r9,%rax,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%r8,%rax,8), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, (%r8,%rax,8)
    inc %rax
    jmp 3b
4:
    mov 48(%rsp), %rdi
    mov 48(%rsp), %rsi
    mov 72(%rsp), %rcx
    call .Ldot
    movsd %xmm0, 88(%rsp)        # rr_new
    divsd 80(%rsp), %xmm0        # beta
    movsd 88(%rsp), %xmm2
    movsd %xmm2, 80(%rsp)        # rr = rr_new

    # p = r + beta p
    mov 48(%rsp), %rdi
    mov 56(%rsp), %rsi
    mov 72(%rsp), %rcx
    xor %eax, %eax
5:
    cmp %rcx, %rax
    jge .Liter
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdi,%rax,8), %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    inc %rax
    jmp 5b

.Ldone:
    movsd 80(%rsp), %xmm0
    add $104, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# dot: rdi=a, rsi=b, rcx=n -> xmm0
.Ldot:
    xorpd %xmm0, %xmm0
    xor %eax, %eax
1:
    cmp %rcx, %rax
    jge 2f
    movsd (%rdi,%rax,8), %xmm1
    mulsd (%rsi,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp 1b
2:
    ret

# apply: rdi=u, rsi=v; dims from stack (offset +8 due to return address)
.Lapply:
    mov 8(%rsp), %r8             # nx
    mov 16(%rsp), %r9            # ny
    mov 24(%rsp), %r10           # nz
    mov %r9, %r11
    imul %r10, %r11              # ny*nz
    lea -1(%r8), %r12
    lea -1(%r9), %r13
    lea -1(%r10), %r14
    mov $6, %eax
    cvtsi2sd %rax, %xmm7
    xor %eax, %eax               # c
    xor %ebx, %ebx               # i
.Li:
    xor %ecx, %ecx               # j
.Lj:
    xor %edx, %edx               # k
.Lk:
    movsd (%rdi,%rax,8), %xmm0
    mulsd %xmm7, %xmm0
    test %rbx, %rbx
    jle 1f
    mov %rax, %r15
    sub %r11, %r15
    subsd (%rdi,%r15,8), %xmm0
1:
    cmp %r12, %rbx
    jge 2f
    lea (%rax,%r11), %r15
    subsd (%rdi,%r15,8), %xmm0
2:
    test %rcx, %rcx
    jle 3f
    mov %rax, %r15
    sub %r10, %r15
    subsd (%rdi,%r15,8), %xmm0
3:
    cmp %r13, %rcx
    jge 4f
    lea (%rax,%r10), %r15
    subsd (%rdi,%r15,8), %xmm0
4:
    test %rdx, %rdx
    jle 5f
    subsd -8(%rdi,%rax,8), %xmm0
5:
    cmp %r14, %rdx
    jge 6f
    subsd 8(%rdi,%rax,8), %xmm0
6:
    movsd %xmm0, (%rsi,%rax,8)
    inc %rax
    inc %rdx
    cmp %r10, %rdx
    jl .Lk
    inc %rcx
    cmp %r9, %rcx
    jl .Lj
    inc %rbx
    cmp %r8, %rbx
    jl .Li
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
