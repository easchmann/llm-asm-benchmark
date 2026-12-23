# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# SysV AMD64 arguments:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key t, idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }.
#
# Branchless search invariant: the answer lies in [base, base+len].
# Each step checks sorted[base+half] against key and moves base up by
# half when that element is smaller. Once len == 1, base is the only
# candidate, so the result is base + (sorted[base] < key).

    .text
    .globl lower_bound
    .type  lower_bound, @function
    .p2align 4
lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rsi, %r12            # r12 = sorted
    mov  %rdi, %r13            # r13 = n
    mov  %rcx, %r14            # r14 = keys cursor
    mov  %r8,  %rbx            # rbx = idx cursor
    mov  %rdx, %r15            # r15 = queries remaining

    test %r15, %r15
    jle  .Lexit

.Lquery:
    mov  (%r14), %r10          # r10 = key
    add  $8, %r14
    xor  %esi, %esi            # rsi = base = 0
    mov  %r13, %rdi            # rdi = len = n

.Lloop:
    cmp  $1, %rdi
    jbe  .Lfinal               # len <= 1
    mov  %rdi, %rax
    shr  $1, %rax              # rax = half = len / 2
    lea  (%rsi,%rax), %rcx     # rcx = base + half
    mov  (%r12,%rcx,8), %rdx   # rdx = sorted[base + half]
    cmp  %r10, %rdx            # flags from rdx - key
    cmovl %rcx, %rsi           # if sorted[base+half] < key: base += half
    sub  %rax, %rdi            # len -= half
    jmp  .Lloop

.Lfinal:
    mov  (%r12,%rsi,8), %rdx   # rdx = sorted[base]
    xor  %eax, %eax
    cmp  %r10, %rdx            # flags from sorted[base] - key
    setl %al                   # al = (sorted[base] < key)
    add  %rsi, %rax            # result = base + that
    mov  %rax, (%rbx)
    add  $8, %rbx

    dec  %r15
    jnz  .Lquery

.Lexit:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
