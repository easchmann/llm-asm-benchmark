# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t in 0..q-1:
#   idx[t] = smallest i in 0..n with (i == n or sorted[i] >= keys[t])
#
# Binary search over sorted for each key.
# Register usage (System V):
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx (scratch as needed)
#   r9  = t (query index)
#   r10 = current key
#   rax = lo
#   r11 = hi
#   rbx = mid (callee-saved, pushed/popped)

    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    push rbx

    xor r9d, r9d                # t = 0
    test rdx, rdx
    je .Ldone                   # q == 0 (defensive; spec says q >= 1)

.Lquery:
    mov r10, [rcx + r9*8]       # key = keys[t]
    xor eax, eax                # lo = 0
    mov r11, rdi                # hi = n

    # Invariant: all indices < lo have sorted[] < key,
    #            all indices >= hi have sorted[] >= key.
.Lsearch:
    cmp rax, r11                # lo >= hi ?
    jae .Lfound

    # mid = lo + (hi - lo) / 2   (overflow-safe)
    mov rbx, r11
    sub rbx, rax
    shr rbx, 1
    add rbx, rax

    cmp [rsi + rbx*8], r10      # sorted[mid] vs key
    jge .Ltake_hi               # sorted[mid] >= key -> answer is <= mid
    lea rax, [rbx + 1]          # sorted[mid] <  key -> answer is > mid
    jmp .Lsearch

.Ltake_hi:
    mov r11, rbx                # hi = mid
    jmp .Lsearch

.Lfound:
    mov [r8 + r9*8], rax        # idx[t] = lo (== n if key > all elements)
    inc r9
    cmp r9, rdx
    jb .Lquery

.Ldone:
    pop rbx
    ret

    .size lower_bound, . - lower_bound
