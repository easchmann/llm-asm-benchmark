.text
.globl sort8
.type sort8, @function

sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a (pointer to array)
    
    # Compute number of groups: n / 8
    movq $0, %rax
    shrq $3, %rdi          # rdi = n / 8 = number of groups
    testq %rdi, %rdi
    jz .Ldone              # if 0 groups, nothing to do (though n is positive)

.Lgroup_loop:
    # Sort the 8 elements starting at rsi
    # Elements are at rsi+0, rsi+8, ..., rsi+56
    
    # Insertion sort for indices 1 through 7
    movq $1, %rcx          # i = 1
    
.Li_loop:
    cmpq $7, %rcx
    jg .Lnext_group
    
    # Load key = a[i]
    leaq 8(%rcx), %rax
    movq (%rsi,%rax,1), %rax   # rax = key = a[i]
    
    # j = i - 1
    decq %rcx                 # now rcx = i-1, but we need to preserve i... 
    # Actually let me restructure: use rax for key, rcx for i, rdx for j
    
    # Let me redo this more carefully
    # I'll use: rcx = i, rdx = j, r8 = key
    # But I already messed up. Let me restart the inner loop logic.
    
    # Actually, let me redo the whole thing properly.
    jmp .Lfixup  # this is a placeholder, let me rewrite cleanly

.Lfixup:
    # Start over with clean register usage:
    # rcx = i (outer), rdx = j (inner), r8 = key
    
    # Reset for this group
    movq $1, %rcx
    
.Li_loop2:
    cmpq $7, %rcx
    jg .Lnext_group
    
    # key = a[rcx]
    leaq (%rsi,%rcx,8), %r9
    movq (%r9), %r8          # r8 = key
    
    # j = rcx - 1
    movq %rcx, %rdx
    decq %rdx                # rdx = j = i-1
    
.Lj_loop:
    # while j >= 0 and a[j] > key:
    cmpq $0, %rdx
    jl .Lplace_key
    
    # load a[j]
    leaq (%rsi,%rdx,8), %r9
    movq (%r9), %rax         # rax = a[j]
    
    # signed compare: if a[j] > key
    cmpq %r8, %rax
    jle .Lplace_key          # if a[j] <= key, stop
    
    # shift: a[j+1] = a[j]
    leaq (%rsi,%rdx,8), %r9
    addq $8, %r9
    movq %rax, (%r9)        # a[j+1] = a[j]
    
    decq %rdx                # j--
    jmp .Lj_loop
    
.Lplace_key:
    # a[j+1] = key
    leaq (%rsi,%rdx,8), %r9
    addq $8, %r9
    movq %r8, (%r9)
    
    incq %rcx                # i++
    jmp .Li_loop2
    
.Lnext_group:
    # Advance to next group
    addq $64, %rsi
    decq %rdi
    jnz .Lgroup_loop
    
.Ldone:
    ret

.size sort8, .-sort8
