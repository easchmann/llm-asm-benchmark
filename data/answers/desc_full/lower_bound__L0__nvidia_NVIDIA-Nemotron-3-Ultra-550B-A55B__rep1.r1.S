.section .text
.global lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64 calling convention:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
    push %rbx                 # save callee-saved register

    mov %rcx, %rbx            # rbx = keys pointer
    mov %rdx, %r9             # r9  = q (number of queries)
    mov %r8,  %r10            # r10 = idx pointer (output array)
    xor %r8,  %r8             # r8  = t (loop index, 0..q-1)

    test %r9, %r9
    jz .Lend                  # if q == 0, nothing to do

.Lloop_t:
    mov (%rbx,%r8,8), %r11    # r11 = keys[t]

    # Binary search for lower bound of r11 in sorted[0..n-1]
    xor %rax, %rax            # lo = 0
    mov %rdi, %rdx            # hi = n
    jmp .Lbs_cond

.Lbs_loop:
    mov %rdx, %rcx
    sub %rax, %rcx            # rcx = hi - lo
    shr %rcx                  # rcx = (hi - lo) / 2  (non-negative, logical shift ok)
    add %rax, %rcx            # rcx = mid = lo + (hi - lo)/2

    cmp (%rsi,%rcx,8), %r11   # compare sorted[mid] with key (sets flags for key - sorted[mid])
    jle .Lhi_update           # if key <= sorted[mid] (i.e., sorted[mid] >= key) -> hi = mid

    # sorted[mid] < key  => lo = mid + 1
    lea 1(%rcx), %rax
    jmp .Lbs_cond

.Lhi_update:
    # sorted[mid] >= key => hi = mid
    mov %rcx, %rdx

.Lbs_cond:
    cmp %rax, %rdx
    jl .Lbs_loop              # continue while lo < hi

    # store result
    mov %rax, (%r10,%r8,8)    # idx[t] = lo

    inc %r8
    cmp %r8, %r9
    jl .Lloop_t

.Lend:
    pop %rbx
    ret

.size lower_bound, .-lower_bound
