    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save n and q into callee-saved? We'll just move to registers we can clobber.
    movq    %rdi, %r10          # r10 = n
    movq    %rdx, %r9           # r9  = q (loop counter)

    testq   %r9, %r9
    jz      .Ldone              # if q == 0, return

.Lloop:
    movq    (%rcx), %r11        # r11 = keys[t]

    # Binary search : lo = 0, hi = n
    xorl    %eax, %eax          # rax = lo = 0
    movq    %r10, %rdx          # rdx = hi = n

.Lbinary:
    cmpq    %rdx, %rax
    jge     .Lfound             # if lo >= hi, search done

    # mid = lo + (hi - lo) / 2
    movq    %rdx, %rdi
    subq    %rax, %rdi          # rdi = hi - lo
    shrq    $1, %rdi            # rdi = (hi - lo) / 2
    addq    %rax, %rdi          # rdi = mid

    # if sorted[mid] >= key, hi = mid ; else lo = mid+1
    cmpq    %r11, (%rsi,%rdi,8) # signed compare: sorted[mid] - key
    jge     .Lgo_hi
    leaq    1(%rdi), %rax       # lo = mid + 1
    jmp     .Lbinary

.Lgo_hi:
    movq    %rdi, %rdx          # hi = mid
    jmp     .Lbinary

.Lfound:
    # store result at idx[t]
    movq    %rax, (%r8)

    # advance pointers
    addq    $8, %rcx            # keys++
    addq    $8, %r8             # idx++
    decq    %r9
    jnz     .Lloop

.Ldone:
    ret

.size lower_bound, .-lower_bound
