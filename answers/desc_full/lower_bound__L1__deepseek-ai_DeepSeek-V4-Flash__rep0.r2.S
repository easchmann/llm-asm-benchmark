I see the issue - the preprocessor is interpreting the square brackets in the comments. I need to remove or adjust the comments that contain square brackets. Here's the corrected implementation:

```asm
.globl lower_bound

.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# Standard binary search: low = 0, high = n
# while low < high:
#   mid = low + (high - low) / 2
#   if sorted[mid] >= key: high = mid
#   else:                  low = mid + 1
# result = low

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
    xor %ecx, %ecx          # low = 0
    mov %r14, %rax          # high = n

.Lbinloop:
    cmp %rax, %rcx
    jge .Lfound             # low >= high, done

    mov %rax, %rsi
    sub %rcx, %rsi
    shr %rsi                # (high - low) / 2
    add %rcx, %rsi          # mid = low + (high - low) / 2

    mov (%r15,%rsi,8), %rdi # sorted[mid]
    cmp %rdx, %rdi
    jl .Lright_move         # if sorted[mid] < key, move right
    # else: sorted[mid] >= key, move left
    mov %rsi, %rax          # high = mid
    jmp .Lbinloop

.Lright_move:
    lea 1(%rsi), %rcx       # low = mid + 1
    jmp .Lbinloop

.Lfound:
    mov %rcx, (%rbx,%rbp,8) # idx[t] = low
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
