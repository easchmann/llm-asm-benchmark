.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # align stack to 16 bytes

    mov %rdi, %r14          # n
    mov %rsi, %r15          # sorted
    mov %rdx, %r13          # q
    mov %rcx, %r12          # keys
    mov %r8, %rbx           # idx

    xor %ebp, %ebp          # t = 0

.Lloop_t:
    cmp %r13, %rbp
    jge .Ldone

    mov (%r12,%rbp,8), %rdx # key = keys[t]
    mov %r14, %rax          # low = n
    xor %ecx, %ecx          # high = 0 (in this layout we do low = n, high = 0)

    # Standard binary search: while low > high
.Lbinloop:
    cmp %rcx, %rax
    jle .Lfound

    mov %rax, %rsi
    sub %rcx, %rsi
    shr %rsi                # mid = low + (high-low)/2? Actually we are doing high = 0, low = n, so mid = (low+high)/2 with unsigned adjust
    add %rcx, %rsi
    # rsi = mid

    mov (%r15,%rsi,8), %rdi # sorted[mid]
    cmp %rdx, %rdi
    jge .Lright_move        # if sorted[mid] >= key, go left (low = mid)
    # else sorted[mid] < key, go right (high = mid+1)
    lea 1(%rsi), %rcx       # high = mid+1
    jmp .Lbinloop

.Lright_move:
    mov %rsi, %rax          # low = mid
    jmp .Lbinloop

.Lfound:
    mov %rax, (%rbx,%rbp,8) # idx[t] = low
    inc %rbp
    jmp .Lloop_t

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
