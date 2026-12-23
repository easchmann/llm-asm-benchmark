    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    test    %rdx, %rdx
    jz      .Ldone_q
    # callee-saved registers we use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rdi, %r15              # r15 = n (constant)
.Lquery_loop:
    mov     (%rcx), %r14            # r14 = key = keys[t]
    xor     %ebx, %ebx              # rbx = lo = 0
    mov     %r15, %r12              # r12 = hi = n
.Lbsearch:
    cmp     %r12, %rbx              # lo < hi ?
    jae     .Lstore
    # mid = (lo + hi) / 2   (lo < hi <= n <= INT64_MAX, no overflow)
    mov     %rbx, %rax
    add     %r12, %rax
    shr     %rax                    # rax = mid
    mov     (%rsi,%rax,8), %r13     # r13 = sorted[mid]
    cmp     %r14, %r13              # sorted[mid] vs key
    jge     .Lge                    # sorted[mid] >= key -> hi = mid
    lea     1(%rax), %rbx           # sorted[mid] <  key -> lo = mid + 1
    jmp     .Lbsearch
.Lge:
    mov     %rax, %r12              # hi = mid
    jmp     .Lbsearch
.Lstore:
    mov     %rbx, (%r8)             # idx[t] = lo (== smallest i with i==n or sorted[i]>=key)
    add     $8, %rcx
    add     $8, %r8
    dec     %rdx
    jnz     .Lquery_loop
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
.Ldone_q:
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
