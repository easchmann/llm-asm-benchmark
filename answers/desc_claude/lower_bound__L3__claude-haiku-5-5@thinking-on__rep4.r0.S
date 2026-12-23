    .text
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# Arguments (System V):
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Register use:
#   rbx = keys, r12 = idx, r13 = q, r14 = n, r15 = sorted
#   r9  = i (outer index)
#   r10 = key k
#   rax = base pointer, r11 = len
#   rdx = half, r8 = candidate pointer, rcx = loaded value

lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rcx, %rbx          # keys
    mov     %r8,  %r12          # idx
    mov     %rdx, %r13          # q
    mov     %rdi, %r14          # n
    mov     %rsi, %r15          # sorted

    xor     %r9d, %r9d          # i = 0

.Louter:
    cmp     %r13, %r9
    jge     .Ldone

    mov     (%rbx,%r9,8), %r10  # k = keys[i]
    mov     %r15, %rax          # base = sorted
    mov     %r14, %r11          # len = n

    # Invariant: answer lies in [base, base+len].
    # Loop while len > 1.
.Lsearch:
    cmp     $1, %r11
    jle     .Lfinal

    mov     %r11, %rdx
    shr     $1, %rdx            # half = len / 2
    lea     (%rax,%rdx,8), %r8  # cand = base + half
    mov     (%r8), %rcx         # cand[0]
    cmp     %r10, %rcx          # flags: cand[0] - k
    cmovl   %r8, %rax           # if cand[0] < k: base = cand
    sub     %rdx, %r11          # len -= half
    jmp     .Lsearch

    # len == 1: answer is base or base+1
.Lfinal:
    xor     %ecx, %ecx
    cmp     %r10, (%rax)        # flags: *base - k
    setl    %cl                 # cl = (*base < k)
    sub     %r15, %rax          # byte offset from sorted
    sar     $3, %rax            # element index
    add     %rcx, %rax          # + (*base < k)

    mov     %rax, (%r12,%r9,8)  # idx[i] = result
    inc     %r9
    jmp     .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
