    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # System V calling convention:
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx

    # Save callee-saved registers
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    movq %rsp, %rbp
    subq $16, %rsp        # align to 16 bytes

    # Save arguments to callee-saved registers
    movq %rdi, %r12       # n
    movq %rsi, %r13       # sorted
    movq %rdx, %r14       # q
    movq %rcx, %r15       # keys
    movq %r8, %r11        # idx

    # Check if q == 0
    cmpq $0, %r14
    je .Ldone

    xorq %rax, %rax       # t = 0

.Lquery_loop:
    # t is in %rax
    # Load keys[t]
    movq %r15, %rcx
    shlq $3, %rcx
    addq %r15, %rcx
    movq (%rcx), %rcx     # key = keys[t]

    # Binary search: lo = 0, hi = n
    xorq %rdx, %rdx       # lo = 0
    movq %r12, %r8        # hi = n

.Lbs_loop:
    cmpq %r8, %rdx
    jge .Lbs_done

    # mid = lo + (hi - lo) / 2
    movq %r8, %r9
    subq %rdx, %r9        # hi - lo
    sarq $0, %r9          # (hi - lo) / 2
    addq %rdx, %r9        # mid

    # sorted[mid]
    movq %r9, %rax
    shlq $3, %rax         # mid * 8
    addq %r13, %rax
    movq (%rax), %rax     # sorted[mid]

    # Compare sorted[mid] with key
    cmpq %rcx, %rax
    jge .Lbs_hi_le_mid

    # sorted[mid] < key: lo = mid + 1
    addq $1, %r9
    movq %r9, %rdx
    jmp .Lbs_loop

.Lbs_hi_le_mid:
    # sorted[mid] >= key: hi = mid
    movq %r9, %r8
    jmp .Lbs_loop

.Lbs_done:
    # lo = %rdx is the answer
    movq %r11, %rcx
    shlq $3, %rax
    addq %r11, %rax
    movq %rdx, (%rax)     # idx[t] = lo

    # Next query
    addq $1, %rax
    cmpq %r14, %rax
    jl .Lquery_loop
    jmp .Ldone

.Ldone:
    # Epilogue
    leaveq
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size lower_bound, .-lower_bound
