.globl sort8
.text

sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # rdi = n, rsi = a
    # Compute number of groups = n/8
    movq %rdi, %rax
    shrq $3, %rax           # rax = n/8 (number of groups)
    testq %rax, %rax
    jz .Ldone               # if n=0, return
    
    movq %rax, %r8          # r8 = loop count
    xorl %r9d, %r9d         # r9 = group index (0-based)
    movq %rsi, %rbx         # rbx = pointer to current group
    
.Louter_loop:
    # Sort the 8 elements at [rbx] using a sorting network
    
    # Load 8 elements into registers
    movq 0(%rbx), %rax
    movq 8(%rbx), %rcx
    movq 16(%rbx), %rdx
    movq 24(%rbx), %rsi
    movq 32(%rbx), %rdi
    movq 40(%rbx), %r10
    movq 48(%rbx), %r11
    movq 56(%rbx), %r12
    
    # Sorting network for 8 elements (optimal 19 comparators)
    # Elements: 0=rax, 1=rcx, 2=rdx, 3=rsi, 4=rdi, 5=r10, 6=r11, 7=r12
    
    # Stage 1: (0,1) (2,3) (4,5) (6,7)
    cmpq %rcx, %rax
    jle 1f
    xchgq %rax, %rcx
1:
    cmpq %rsi, %rdx
    jle 2f
    xchgq %rdx, %rsi
2:
    cmpq %r10, %rdi
    jle 3f
    xchgq %rdi, %r10
3:
    cmpq %r12, %r11
    jle 4f
    xchgq %r11, %r12
4:
    
    # Stage 2: (0,2) (1,3) (4,6) (5,7)
    cmpq %rdx, %rax
    jle 5f
    xchgq %rax, %rdx
5:
    cmpq %rsi, %rcx
    jle 6f
    xchgq %rcx, %rsi
6:
    cmpq %r11, %rdi
    jle 7f
    xchgq %rdi, %r11
7:
    cmpq %r12, %r10
    jle 8f
    xchgq %r10, %r12
8:
    
    # Stage 3: (1,2) (5,6) (0,4) (3,7)
    cmpq %rdx, %rcx
    jle 9f
    xchgq %rcx, %rdx
9:
    cmpq %r11, %r10
    jle 10f
    xchgq %r10, %r11
10:
    cmpq %rdi, %rax
    jle 11f
    xchgq %rax, %rdi
11:
    cmpq %r12, %rsi
    jle 12f
    xchgq %rsi, %r12
12:
    
    # Stage 4: (1,5) (2,6)
    cmpq %r10, %rcx
    jle 13f
    xchgq %rcx, %r10
13:
    cmpq %r11, %rdx
    jle 14f
    xchgq %rdx, %r11
14:
    
    # Stage 5: (1,4) (3,6)
    cmpq %rdi, %rcx
    jle 15f
    xchgq %rcx, %rdi
15:
    cmpq %r11, %rsi
    jle 16f
    xchgq %rsi, %r11
16:
    
    # Stage 6: (2,4) (3,5)
    cmpq %rdi, %rdx
    jle 17f
    xchgq %rdx, %rdi
17:
    cmpq %r10, %rsi
    jle 18f
    xchgq %rsi, %r10
18:
    
    # Stage 7: (3,4)
    cmpq %rdi, %rsi
    jle 19f
    xchgq %rsi, %rdi
19:
    
    # Store sorted values back to memory
    movq %rax, 0(%rbx)
    movq %rcx, 8(%rbx)
    movq %rdx, 16(%rbx)
    movq %rsi, 24(%rbx)
    movq %rdi, 32(%rbx)
    movq %r10, 40(%rbx)
    movq %r11, 48(%rbx)
    movq %r12, 56(%rbx)
    
    # Advance to next group
    addq $64, %rbx
    incq %r9
    cmpq %r8, %r9
    jl .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
