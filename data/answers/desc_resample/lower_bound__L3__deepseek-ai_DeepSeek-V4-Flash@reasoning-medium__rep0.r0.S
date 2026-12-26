.text
.globl lower_bound
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    leaq    (%rcx,%rdx,8), %r9    # r9 = keys + 8*q (end pointer)

.Lloop:
    cmpq    %r9, %rcx             # while (keys < keys_end)
    jae     .Ldone

    movq    (%rcx), %r10          # key = *keys

    # binary search on sorted[0..n-1]
    xorl    %eax, %eax            # lo = 0
    movq    %rdi, %r11            # hi = n

.Lbin:
    cmpq    %rax, %r11            # if (lo >= hi) exit
    jle     .Lbin_done

    movq    %r11, %rdx
    subq    %rax, %rdx            # hi - lo
    shrq    $1, %rdx              # (hi - lo) / 2
    addq    %rax, %rdx            # mid = lo + (hi - lo)/2

    cmpq    %r10, (%rsi,%rdx,8)   # compare sorted[mid] with key
    jl      .Lset_lo              # if sorted[mid] < key

    movq    %rdx, %r11            # hi = mid
    jmp     .Lbin

.Lset_lo:
    leaq    1(%rdx), %rax         # lo = mid + 1
    jmp     .Lbin

.Lbin_done:
    movq    %rax, (%r8)           # *idx = lo
    addq    $8, %rcx              # advance keys
    addq    $8, %r8               # advance idx
    jmp     .Lloop

.Ldone:
    ret
