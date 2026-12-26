.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    mov %rdi, %r15        # n
    mov %rsi, %r14        # sorted
    mov %rdx, %r13        # q
    mov %rcx, %r12        # keys
    mov %r8, %rbp         # idx

    xor %ebx, %ebx        # t = 0

.Lloop_keys:
    cmp %r13, %rbx
    jge .Ldone

    mov (%r12,%rbx,8), %r9   # q = keys[t]

    # Standard lower_bound binary search
    mov $0, %rax          # low = 0
    mov %r15, %rdx        # high = n
.Lbin_search:
    cmp %rdx, %rax
    jge .Lfound           # low >= high

    mov %rax, %r10
    add %rdx, %r10
    shr $1, %r10          # mid = (low+high)/2

    mov (%r14,%r10,8), %r11  # sorted[mid]
    cmp %r9, %r11
    jl .Lgo_right
    # if sorted[mid] >= q : high = mid
    mov %r10, %rdx
    jmp .Lbin_search
.Lgo_right:
    # else : low = mid+1
    lea 1(%r10), %rax
    jmp .Lbin_search

.Lfound:
    mov %rax, (%rbp,%rbx,8)   # idx[t] = low
    inc %rbx
    jmp .Lloop_keys

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
