    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # Callee-saved: rbx, rbp, r12-r15

    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    # Copy arguments to callee-saved registers
    mov    %rdi, %r12        # n
    mov    %rsi, %r13        # sorted
    mov    %rdx, %r14        # q
    mov    %rcx, %r15        # keys
    mov    %r8,  %rbp        # idx
    
    # Loop over t = 0 .. q-1
    xor    %ebx, %ebx        # t = 0
.Lloop_t:
    cmp    %r14, %rbx
    jge    .Ldone
    
    # Binary search for keys[t]
    mov    (%r15,%rbx,8), %r9  # key = keys[t]
    xor    %eax, %eax          # lo = 0
    mov    %r12, %r10          # hi = n
    
.Lwhile:
    cmp    %r10, %rax
    jge    .Lstore
    
    # mid = lo + (hi - lo) / 2
    mov    %rax, %rdx
    sub    %rax, %r10          # rdx = hi - lo (temporary)
    shr    %r10                # (hi - lo) / 2
    add    %r10, %rax          # mid = lo + (hi-lo)/2
    mov    %rdx, %r10          # restore hi (since rdx had original hi - lo, so hi = lo + rdx)
    add    %rdx, %r10          # r10 = lo + (hi-lo) = original hi
    
    # Compare sorted[mid] < key
    mov    (%r13,%rax,8), %r11
    cmp    %r9, %r11
    jge    .Lhigher
    # sorted[mid] < key -> lo = mid + 1
    inc    %rax
    jmp    .Lwhile
    
.Lhigher:
    # sorted[mid] >= key -> hi = mid
    mov    %rax, %r10
    jmp    .Lwhile
    
.Lstore:
    mov    %rax, (%rbp,%rbx,8)  # idx[t] = lo
    inc    %rbx
    jmp    .Lloop_t
    
.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size lower_bound, .-lower_bound
