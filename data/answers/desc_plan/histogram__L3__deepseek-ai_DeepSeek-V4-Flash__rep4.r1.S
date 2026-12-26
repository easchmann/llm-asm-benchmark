.globl histogram
.text

histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12           # r12 = n
    movq %rsi, %r13           # r13 = data pointer
    movq %rdx, %r14           # r14 = nbins
    movq %rcx, %r15           # r15 = hist pointer

    # Zero the hist array
    xorl %eax, %eax           # eax = 0
    movq %r14, %rbx           # rbx = nbins loop counter
    testq %rbx, %rbx
    jz .Linit_done
    
.Linit_loop:
    movq %rax, (%r15,%rbx,8)  # hist[rbx] = 0 (use rbx as index)
    decq %rbx
    jnz .Linit_loop

.Linit_done:

    # Main vectorized loop: process 8 data elements at a time
    # rbx will be our index i
    xorl %ebx, %ebx           # i = 0
    
    # Check if n >= 8
    cmpq $8, %r12
    jb .Ltail

.Lvector_loop:
    # Process 8 elements starting at data + i*8
    vmovdqu (%r13,%rbx,8), %ymm0   # load 8 longs

    # Extract and increment for each of the 8 values
    vpextrq $0, %xmm0, %rax
    incq (%r15,%rax,8)
    
    vpextrq $1, %xmm0, %rax
    incq (%r15,%rax,8)
    
    vpextrq $2, %xmm0, %rax
    incq (%r15,%rax,8)
    
    vpextrq $3, %xmm0, %rax
    incq (%r15,%rax,8)
    
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %rax
    incq (%r15,%rax,8)
    
    vpextrq $1, %xmm1, %rax
    incq (%r15,%rax,8)
    
    vpextrq $2, %xmm1, %rax
    incq (%r15,%rax,8)
    
    vpextrq $3, %xmm1, %rax
    incq (%r15,%rax,8)

    # Advance i by 8
    addq $8, %rbx
    leaq 8(%rbx), %rax         # rax = i + 8
    cmpq %r12, %rax            # compare (i+8) with n
    jbe .Lvector_loop          # continue if i+8 <= n

.Ltail:
    # Tail loop: process remaining elements
    cmpq %r12, %rbx
    jae .Ldone

.Ltail_loop:
    movq (%r13,%rbx,8), %rax   # load data[i]
    incq (%r15,%rax,8)         # increment hist[value]
    incq %rbx                  # i++
    cmpq %r12, %rbx
    jb .Ltail_loop

.Ldone:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
