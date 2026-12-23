    .text
    .globl lower_bound
    .type lower_bound,@function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (System V AMD64 ABI):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each query t in [0, q), performs a classic binary search
# lower_bound over sorted[0..n) and stores the result in idx[t].

lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    xor     %r9, %r9              # t = 0

.Louter:
    cmp     %rdx, %r9
    jge     .Ldone

    mov     (%rcx,%r9,8), %r13    # key = keys[t]
    xor     %ebx, %ebx            # lo = 0
    mov     %rdi, %r12            # hi = n

.Linner:
    cmp     %r12, %rbx
    jge     .Lstore

    mov     %rbx, %rax
    add     %r12, %rax
    shr     $1, %rax              # mid = (lo + hi) / 2

    mov     (%rsi,%rax,8), %r14   # r14 = sorted[mid]
    cmp     %r13, %r14            # flags = r14 - r13 (sorted[mid] - key)
    jl      .Lgo_right            # if sorted[mid] < key -> search right half

    mov     %rax, %r12            # hi = mid
    jmp     .Linner

.Lgo_right:
    lea     1(%rax), %rbx         # lo = mid + 1
    jmp     .Linner

.Lstore:
    mov     %rbx, (%r8,%r9,8)     # idx[t] = lo
    inc     %r9
    jmp     .Louter

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound
