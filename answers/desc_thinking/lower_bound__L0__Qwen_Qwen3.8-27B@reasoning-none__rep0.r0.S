    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # System V calling convention:
    # %rdi = n
    # %rsi = sorted (const long *)
    # %rdx = q
    # %rcx = keys (const long *)
    # %r8  = idx (long *)
    
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = sorted
    movq %rdx, %r13      # r13 = q
    movq %rcx, %r14      # r14 = keys
    movq %r8, %r15       # r15 = idx
    
    testq %r13, %r13
    jz .Ldone
    
    xorl %eax, %eax      # t = 0
.Louter:
    # lo = 0, hi = n
    xorq %r10, %r10      # lo = 0
    movq %rbx, %r11      # hi = n
    
    # key = keys[t]
    leaq (%r14, %rax, 8), %rcx
    movq (%rcx), %r9     # r9 = keys[t]
    
    .Lbinsearch:
    cmpq %r11, %r10
    jge .Lbinsearch_done
    
    # mid = lo + (hi - lo) / 2
    movq %r11, %rax
    subq %r10, %rax      # rax = hi - lo
    shrq $1, %rax        # rax = (hi - lo) / 2
    addq %r10, %rax      # rax = mid
    
    # sorted[mid]
    movq %rax, %rcx
    salq %rcx, $3
    addq %r12, %rcx
    movq (%rcx), %rcx    # rcx = sorted[mid]
    
    # if sorted[mid] < key
    cmpq %r9, %rcx
    jge .Lhi_eq_mid
    # lo = mid + 1
    addq $1, %rax        # rax = mid + 1
    movq %rax, %r10      # lo = mid + 1
    jmp .Lbinsearch
    .Lhi_eq_mid:
    # hi = mid
    movq %rax, %r11      # hi = mid
    jmp .Lbinsearch
    
    .Lbinsearch_done:
    # idx[t] = lo
    leaq (%r15, %rax, 8), %rcx
    movq %r10, (%rcx)
    
    addq $1, %rax
    cmpq %r13, %rax
    jl .Louter
    
    .Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size lower_bound, .-lower_bound
