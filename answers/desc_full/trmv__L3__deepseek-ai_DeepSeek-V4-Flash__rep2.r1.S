.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # n
    mov %rsi, %r12          # L base
    mov %rdx, %r13          # x base
    mov %rcx, %r14          # y base

    # Simple scalar implementation
    xor %ebx, %ebx          # i = 0

.Ls_row:
    cmp %r15, %rbx
    jge .Ldone

    xorpd %xmm0, %xmm0      # sum = 0.0
    xor %ecx, %ecx          # j = 0

.Ls_inner:
    cmp %rbx, %rcx
    jg .Ls_store

    # Compute L[i*n + j]
    mov %r15, %rax
    imul %rbx, %rax         # i*n
    add %rcx, %rax          # + j
    shl $3, %rax            # *8 (double size)
    movsd (%r12,%rax), %xmm1   # L[i,j]

    # Load x[j]
    mov %rcx, %rax
    shl $3, %rax            # j*8
    movsd (%r13,%rax), %xmm2   # x[j]

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    inc %rcx
    jmp .Ls_inner

.Ls_store:
    # store result to y[i]
    mov %rbx, %rax
    shl $3, %rax
    movsd %xmm0, (%r14,%rax)

    inc %rbx
    jmp .Ls_row

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
