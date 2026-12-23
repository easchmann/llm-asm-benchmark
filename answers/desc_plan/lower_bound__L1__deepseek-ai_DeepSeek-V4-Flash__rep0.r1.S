    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64 calling convention:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Move arguments to callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r14          # r14 = sorted pointer
    movq    %rdx, %r13          # r13 = q
    movq    %rcx, %rbx          # rbx = keys pointer
    movq    %r8,  %r10          # r10 = idx pointer

    xorl    %eax, %eax          # rax = t (query index) = 0

.Louter:
    cmpq    %r13, %rax          # t < q ?
    jge     .Lexit               # if not, exit

    # Load key[t] into rcx
    movq    (%rbx,%rax,8), %rcx  # rcx = keys[t]

    # Binary search for lower_bound
    # lo = rdi, hi = rsi
    xorl    %edi, %edi          # lo = 0
    movq    %r12, %rsi          # hi = n

.Lbin:
    cmpq    %rsi, %rdi          # lo < hi ?
    jge     .Lstore              # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    movq    %rdi, %rdx          # rdx = lo
    subq    %rdi, %rsi          # rsi = hi - lo (temporarily)
    shrq    $1, %rsi            # rsi = (hi - lo) / 2
    addq    %rdx, %rsi          # rsi = lo + (hi - lo)/2 = mid
    # Now rsi = mid, rdx = lo, but we need hi back
    movq    %r12, %rcx          # rcx = n (temporary, but we need key later)
    # Actually this is getting messy. Let's redo properly.
    
    # Restore proper registers
    movq    %rdx, %rdi          # rdi = lo
    # We lost hi. Let's redo with clean approach.
    
    # Clean binary search:
    # Use rdi = lo, rsi = hi, rdx = mid, r9 = sorted[mid]
    xorl    %edi, %edi          # lo = 0
    movq    %r12, %rsi          # hi = n
    
.Lbin2:
    cmpq    %rsi, %rdi
    jge     .Lstore2
    
    movq    %rdi, %rdx
    addq    %rsi, %rdx
    shrq    $1, %rdx            # rdx = mid
    
    movq    (%r14,%rdx,8), %r9  # r9 = sorted[mid]
    cmpq    %rcx, %r9           # sorted[mid] < key ?
    jl      .Lgo_hi2
    
    movq    %rdx, %rsi          # hi = mid
    jmp     .Lbin2
    
.Lgo_hi2:
    leaq    1(%rdx), %rdi       # lo = mid + 1
    jmp     .Lbin2
    
.Lstore2:
    movq    %rdi, (%r10,%rax,8) # idx[t] = lo
    incq    %rax
    jmp     .Louter

.Lexit:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
