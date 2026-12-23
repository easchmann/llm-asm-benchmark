    .text
    .globl cg
    .type cg, @function

# matvec: rdi = dst, rsi = src. Reads nx, ny, nz from the caller's stack slots.
matvec:
    push %r12
    push %r13
    mov 24(%rsp), %r8
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    mov %r10, %r12
    shl $3, %r12            # nz*8 (y stride in bytes)
    mov %r9, %r13
    imul %r10, %r13
    shl $3, %r13            # ny*nz*8 (x stride in bytes)
    dec %r8
    dec %r9
    dec %r10
    mov %rsi, %r11
    xor %eax, %eax
.Mi:
    xor %ecx, %ecx
.Mj:
    xor %edx, %edx
.Mk:
    movsd (%r11), %xmm0
    mulsd .Lsix(%rip), %xmm0
    test %rdx, %rdx
    jz 1f
    subsd -8(%r11), %xmm0
1:  cmp %r10, %rdx
    jae 2f
    subsd 8(%r11), %xmm0
2:  test %rcx, %rcx
    jz 3f
    sub %r12, %r11
    subsd (%r11), %xmm0
    add %r12, %r11
3:  cmp %r9, %rcx
    jae 4f
    add %r12, %r11
    subsd (%r11), %xmm0
    sub %r12, %r11
4:  test %rax, %rax
    jz 5f
    sub %r13, %r11
    subsd (%r11), %xmm0
    add %r13, %r11
5:  cmp %r8, %rax
    jae 6f
    add %r13, %r11
    subsd (%r11), %xmm0
    sub %r13, %r11
6:  movsd %xmm0, (%rdi)
    add $8, %rdi
    add $8, %r11
    inc %rdx
    cmp %r10, %rdx
    jbe .Mk
    inc %rcx
    cmp %r9, %rcx
    jbe .Mj
    inc %rax
    cmp %r8, %rax
    jbe .Mi
    pop %r13
    pop %r12
    ret

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    mov 120(%rsp), %rax     # work
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %r8, 24(%rsp)
    mov %r9, 32(%rsp)
    mov %rdi, %r12
    imul %rsi, %r12
    imul %rdx, %r12         # N
    mov %rax, %r13          # r
    lea (%rax,%r12,8), %r14 # p
    lea (%r14,%r12,8), %r15 # Ap
    mov %rcx, %rbx          # iters

    mov %r15, %rdi
    mov %r9, %rsi
    call matvec

    mov 24(%rsp), %r8
    xor %eax, %eax
.I:
    movsd (%r8,%rax,8), %xmm0
    subsd (%r15,%rax,8), %xmm0
    movsd %xmm0, (%r13,%rax,8)
    movsd %xmm0, (%r14,%rax,8)
    inc %rax
    cmp %r12, %rax
    jb .I

    pxor %xmm1, %xmm1
    xor %eax, %eax
.D0:
    movsd (%r13,%rax,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm1
    inc %rax
    cmp %r12, %rax
    jb .D0
    movsd %xmm1, 40(%rsp)

.Iter:
    test %rbx, %rbx
    jz .Done
    mov %r15, %rdi
    mov %r14, %rsi
    call matvec

    pxor %xmm1, %xmm1
    xor %eax, %eax
.D1:
    movsd (%r14,%rax,8), %xmm0
    mulsd (%r15,%rax,8), %xmm0
    addsd %xmm0, %xmm1
    inc %rax
    cmp %r12, %rax
    jb .D1
    movsd 40(%rsp), %xmm2
    divsd %xmm1, %xmm2      # alpha

    mov 32(%rsp), %r8
    pxor %xmm3, %xmm3
    xor %eax, %eax
.U:
    movsd (%r14,%rax,8), %xmm0
    mulsd %xmm2, %xmm0
    addsd (%r8,%rax,8), %xmm0
    movsd %xmm0, (%r8,%rax,8)
    movsd (%r15,%rax,8), %xmm0
    mulsd %xmm2, %xmm0
    movsd (%r13,%rax,8), %xmm4
    subsd %xmm0, %xmm4
    movsd %xmm4, (%r13,%rax,8)
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    inc %rax
    cmp %r12, %rax
    jb .U

    movsd 40(%rsp), %xmm5
    movapd %xmm3, %xmm6
    divsd %xmm5, %xmm6      # beta
    movsd %xmm3, 40(%rsp)

    xor %eax, %eax
.P:
    movsd (%r14,%rax,8), %xmm0
    mulsd %xmm6, %xmm0
    addsd (%r13,%rax,8), %xmm0
    movsd %xmm0, (%r14,%rax,8)
    inc %rax
    cmp %r12, %rax
    jb .P

    dec %rbx
    jmp .Iter

.Done:
    movsd 40(%rsp), %xmm0
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
