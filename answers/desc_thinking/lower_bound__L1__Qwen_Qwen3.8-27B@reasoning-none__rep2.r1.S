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
    movq %rsp, %rbp
    subq $16, %rsp        # align to 16 bytes (rbp was at original rsp, now 5 pushes = 40 bytes)
    
    # Save arguments to callee-saved registers
    movq %rdi, %r12       # n
    movq %rsi, %r13       # sorted
    movq %rdx, %r14       # q
    movq %rcx, %r15       # keys
    movq %r8, %r11        # idx (r11 is caller-saved but we'll use it, need to be careful)
    # Actually, let's use different registers. Let me use %r14 for q, and track t in %rax
    
    # r12 = n, r13 = sorted, r14 = q, r15 = keys, r11 = idx
    # We need: t counter, key value, lo, hi
    
    # Check if q == 0
    cmpq $0, %r14
    je .Ldone

.Lquery_loop:
    # t is in %rax
    testq %rax, %rax
    jge .Lprocess_query
    jmp .Ldone  # rax signed, but t >= 0 always, so this shouldn't happen. Let's just use cmpq.

.Lprocess_query:
    # Load keys[t]
    movq %rax, %rcx
    movq (,%r15,8), %rcx   # keys[t] in %rcx

    # Binary search: lo = 0, hi = n
    xorq %rdx, %rdx        # lo = 0
    movq %r12, %r8         # hi = n

.Lbs_loop:
    cmpq %r8, %rdx
    jge .Lbs_done

    # mid = lo + (hi - lo) / 2
    movq %r8, %r9
    subq %rdx, %r9         # hi - lo
    sarq %r9               # (hi - lo) / 2
    addq %rdx, %r9         # mid

    # sorted[mid]
    movq %r9, %rax
    shlq $3, %rax          # mid * 8
    movq (,%r13,8), %rax   # sorted[mid]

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
    movq %rax, %rcx
    movq %rdx, (,%r11,8)   # idx[t] = lo

    # Next query
    addq $1, %rax
    cmpq %r14, %rax
    jl .Lquery_loop
    jmp .Ldone

.Ldone:
    # Epilogue
    leaveq
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size lower_bound, .-lower_bound
