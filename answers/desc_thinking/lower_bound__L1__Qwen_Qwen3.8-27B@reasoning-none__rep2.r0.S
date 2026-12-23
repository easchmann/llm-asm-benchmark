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
    
    # Prologue: save callee-saved registers we'll use
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rbp, %rbp
    leaq -40(%rbp), %rsp
    andq $-16, %rsp
    
    # Save arguments
    movq %rdi, -8(%rbp)    # n
    movq %rsi, -16(%rbp)   # sorted
    movq %rdx, -24(%rbp)   # q
    movq %rcx, -32(%rbp)   # keys
    movq %r8, -40(%rbp)    # idx
    
    # q = query count
    movq -24(%rbp), %rcx
    testq %rcx, %rcx
    je .Ldone
    
.Lquery_loop:
    # rax = query index t
    # We'll track t with %rax
    # Actually, let's restructure: use %rax as t counter
    
    # Initialize t = 0
    movq $0, %rax
    
.Louter:
    cmpq -24(%rbp), %rax   # compare t with q
    jge .Ldone
    
    # Load keys[t]
    movq -32(%rbp), %rcx
    movq (,%rcx,8), %rcx  # keys[t] in %rcx
    
    # Binary search for lower_bound of keys[t] in sorted
    # lo = 0, hi = n
    movq $0, %rdx          # lo
    movq -8(%rbp), %r8     # hi = n
    
.Lbs_loop:
    # if lo >= hi, break
    cmpq %r8, %rdx
    jge .Lbs_done
    
    # mid = lo + (hi - lo) / 2
    subq %rdx, %r8         # hi - lo
    sarq %r8               # (hi - lo) / 2 (arithmetic shift, but non-negative so it's fine)
    addq %rdx, %r8         # mid = lo + (hi - lo)/2
    
    # sorted[mid]
    movq -16(%rbp), %r9
    movq (,%r9,8), %r10    # sorted[mid] in %r10
    
    # if sorted[mid] < keys[t], lo = mid + 1; else hi = mid
    cmpq %rcx, %r10        # sorted[mid] vs keys[t]
    jge .Lbs_hi = mid
    # sorted[mid] < keys[t]: lo = mid + 1
    addq $1, %r8
    movq %r8, %rdx
    jmp .Lbs_loop
    
.Lbs_hi:
    # hi = mid
    movq %r8, %r8          # r8 is already mid
    # Actually, we need to set hi = mid
    # mid was in %r8, so hi = %r8
    # But we modified %r8. Let me redo this.
    
    # Let me restart the binary search logic more carefully.
    
.Lbs_done:
    # lo = %rdx is the answer
    # Store to idx[t]
    movq -40(%rbp), %r11
    movq %rdx, (,%r11,8)   # idx[t] = lo
    
    # Next query
    addq $1, %rax
    jmp .Louter
    
.Ldone:
    # Epilogue
    leaq 40(%rbp), %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size lower_bound, .-lower_bound
