# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# For each key in keys[], find the first index i in sorted[0..n-1] such that
# sorted[i] >= key (binary "lower bound"), and store it in idx[].
# GNU assembler, AT&T syntax, System V AMD64 ABI.

.text
.globl lower_bound
.type  lower_bound, @function
lower_bound:
    # Input registers:
    #   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    push    %rbx                    # rbx is callee-saved; use it for mid

    xor     %r9d, %r9d              # t = 0 (query index)

.Lquery_loop:
    cmp     %rdx, %r9               # t - q
    jge     .Ldone                  # if t >= q, all queries done

    mov     (%rcx,%r9,8), %r10      # r10 = keys[t]

    # Binary search: lo = 0, hi = n
    xor     %r11d, %r11d            # r11 = lo
    mov     %rdi, %rax              # rax = hi

.Lbin_loop:
    cmp     %rax, %r11              # lo - hi
    jge     .Lstore                 # while (lo < hi)

    # mid = lo + (hi - lo) / 2
    mov     %rax, %rbx              # rbx = hi
    sub     %r11, %rbx              # rbx = hi - lo   (always >= 0)
    shr     $1, %rbx                # rbx = (hi - lo) / 2
    add     %r11, %rbx              # rbx = mid

    cmp     %r10, (%rsi,%rbx,8)     # sorted[mid] - key
    jge     .Ltake_hi               # if sorted[mid] >= key -> hi = mid

    lea     1(%rbx), %r11           # lo = mid + 1
    jmp     .Lbin_loop

.Ltake_hi:
    mov     %rbx, %rax              # hi = mid
    jmp     .Lbin_loop

.Lstore:
    mov     %r11, (%r8,%r9,8)       # idx[t] = lo
    inc     %r9
    jmp     .Lquery_loop

.Ldone:
    pop     %rbx
    ret

.size lower_bound, .-lower_bound
