    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone              # if q <= 0, nothing to do

.Louter:
    movq    (%rcx), %r9         # r9 = key
    xorl    %r10d, %r10d        # low = 0
    movq    %rdi, %r11          # high = n

.Lbinary_loop:
    cmpq    %r11, %r10
    jge     .Lfound             # if low >= high, done

    movq    %r10, %rax
    addq    %r11, %rax
    shrq    $1, %rax            # mid = (low + high) / 2

    movq    (%rsi,%rax,8), %r12 # sorted[mid]
    cmpq    %r9, %r12
    jge     .Lgo_left           # if sorted[mid] >= key, search left

    leaq    1(%rax), %r10       # low = mid + 1
    jmp     .Lbinary_loop

.Lgo_left:
    movq    %rax, %r11          # high = mid
    jmp     .Lbinary_loop

.Lfound:
    movq    %r10, (%r8)         # *idx = low
    addq    $8, %rcx            # keys++
    addq    $8, %r8             # idx++
    decq    %rdx                # q--
    jnz     .Louter

.Ldone:
    ret
    .size lower_bound, .-lower_bound
