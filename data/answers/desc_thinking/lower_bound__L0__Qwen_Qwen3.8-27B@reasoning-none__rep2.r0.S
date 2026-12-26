    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # System V ABI:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12   # n
    movq %rsi, %r13   # sorted
    movq %rdx, %r14   # q
    movq %rcx, %r15   # keys
    movq %r8, %rbx    # idx

    movq $0, %r11     # t = 0

.Lt_loop:
    cmpq %r14, %r11
    jge .Ldone

    # Load keys[t]
    movq (%r15, %r11, 8), %rax   # key = keys[t]

    movq $0, %rcx                 # lo = 0
    movq %r12, %rdx               # hi = n

.Lbs_loop:
    cmpq %rdx, %rcx
    jge .Lbs_end

    # mid = lo + (hi - lo) / 2
    movq %rcx, %r10        # save lo
    subq %rcx, %rdx        # rdx = hi - lo
    sarq $1, %rdx          # rdx = (hi - lo) / 2
    addq %r10, %rdx        # rdx = mid

    # sorted[mid]
    movq (%r13, %rdx, 8), %r10  # r10 = sorted[mid]

    # if sorted[mid] < key: lo = mid + 1; else hi = mid
    cmpq %rax, %r10        # compare key vs sorted[mid]
    jge .Lgo_hi            # if key >= sorted[mid], i.e., sorted[mid] <= key

    # sorted[mid] < key: lo = mid + 1
    lea 1(%rdx), %rcx      # lo = mid + 1
    jmp .Lbs_loop

.Lgo_hi:
    # hi = mid
    movq %rdx, %rdx        # already mid, just need to set hi
    # Wait, rdx is already mid. We need hi = mid
    # But rdx holds mid. hi should be mid.
    # Actually we already have mid in rdx.
    # Set hi = mid
    # But we need to keep mid for the next iteration? No.
    # hi = mid means rdx (which was hi) should become mid.
    # mid is in rdx now. So hi = rdx. That's fine.
    # But we used rdx for the computation. Let me trace:
    # Initially rdx = hi.
    # We compute: rdx = (hi - lo) / 2, then rdx = lo + that = mid.
    # So rdx = mid now.
    # For hi = mid: rdx = mid, so hi = rdx. That's already correct!
    # For lo = mid + 1: rcx = rdx + 1.
    # Then loop back.
    jmp .Lbs_loop

.Lbs_end:
    # idx[t] = lo (rcx)
    movq %rcx, (%rbx, %r11, 8)

    # t++
    lea 1(%r11), %r11
    jmp .Lt_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size lower_bound, .-lower_bound
