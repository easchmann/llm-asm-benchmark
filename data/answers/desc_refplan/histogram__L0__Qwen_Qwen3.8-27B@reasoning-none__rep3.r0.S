# x86-64 Linux, System V calling convention
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.text
.globl histogram
.type histogram, @function

histogram:
    # Clear hist: for b = 0; b < nbins; b++ hist[b] = 0
    # rcx = hist, rdx = nbins
    # Use rax as loop index, but we need to preserve rcx (hist pointer) and rdx (nbins)
    # Actually, let's save what we need. All of rdi, rsi, rdx, rcx are caller-saved in the sense that
    # we can use them, but we need to keep the original values or reload from stack.
    # In System V x86-64 Linux:
    #   rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved (volatiles)
    #   rbx, rbp, rsp, r12-r15 are callee-saved
    # Since the function doesn't push anything on the stack (no local vars), and we're only using
    # caller-saved registers, we don't need to save/restore anything. But we need to be careful
    # that the arguments are still available.
    
    # Let's save the arguments to callee-saved registers or reload them.
    # Actually, since we only have two loops and they use different subsets of arguments,
    # let's just save what we need to the stack or use callee-saved registers.
    
    # Simpler: save n (rdi), data (rsi), nbins (rdx), hist (rcx) to local variables on the stack?
    # No, we can't push without adjusting rsp properly, and it's cleaner to use callee-saved regs.
    
    # Let me use rbx for n, r12 for data, r13 for nbins, r14 for hist
    # These are all callee-saved, so we must save/restore them.
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %rbx      # rbx = n
    mov %rsi, %r12      # r12 = data
    mov %rdx, %r13      # r13 = nbins
    mov %rcx, %r14      # r14 = hist
    
    # Loop 1: clear hist[0..nbins-1]
    mov $0, %rax        # b = 0
    test %r13, %r13
    je 2f               # if nbins == 0, skip (but nbins >= 1 per spec)
    
1:
    test %rax, %rax
    # Compare b with nbins
    mov %rax, %rdx      # rdx = b (for comparison)
    cmp %r13, %rdx      # compare b with nbins
    jge 2f              # if b >= nbins, done
    
    mov $0, %rdi
    mov %rdi, 0(%r14,%rdx,8)   # hist[b] = 0
    # Wait, I need to store to hist + b*8
    # Let me redo: store 0 to (r14 + rdx*8)
    
    inc %rax            # b++
    jmp 1b
    
2:
    # Loop 2: for i = 0; i < n; i++ hist[data[i]]++
    mov $0, %rax        # i = 0
    test %rbx, %rbx
    je 4f               # if n == 0, skip (but n >= 1 per spec)
    
3:
    test %rax, %rax
    mov %rax, %rdx      # rdx = i
    cmp %rbx, %rdx      # compare i with n
    jge 4f              # if i >= n, done
    
    # r8 = data[i]
    mov 0(%r12,%rax,8), %r8    # r8 = data[i]
    # hist[r8]++
    lock inc 0(%r14,%r8,8)     # hist[data[i]]++
    
    inc %rax            # i++
    jmp 3b
    
4:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size histogram, .-histogram
