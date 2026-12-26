.globl sort8
.text

sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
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
    
    # Load 8 elements into ymm0
    vmovdqu (%rbx), %ymm0
    
    # Sorting network for 8 elements (signed 64-bit)
    # Stage 1: compare-swap pairs (0,1), (2,3), (4,5), (6,7)
    
    # Extract low 4 elements to perform first set of swaps
    vpermq $0x00, %ymm0, %ymm1    # ymm1 = elements 0,0,1,1 -> not used, better to split via mov
    
    # Since vpermq works on 128-bit lanes, we'll do the network with mixed GPR/vector ops
    # Approach: use GPRs for the network as it's simpler for 8 elements
    
    # Use the stack to temporarily hold the 8 elements
    subq $64, %rsp
    vmovdqu %ymm0, (%rsp)
    
    # Load all 8 elements into GPRs
    movq 0(%rsp), %rax
    movq 8(%rsp), %rcx
    movq 16(%rsp), %rdx
    movq 24(%rsp), %rsi
    movq 32(%rsp), %rdi
    movq 40(%rsp), %r10
    movq 48(%rsp), %r11
    movq 56(%rsp), %r12
    
    # Sorting network: 19 compare-swaps
    # Positions: 0=rax, 1=rcx, 2=rdx, 3=rsi, 4=rdi, 5=r10, 6=r11, 7=r12
    
    # Compare-swap (0,1): rax, rcx
    cmpq %rcx, %rax
    jle 1f
    xchgq %rax, %rcx
1:
    
    # Compare-swap (2,3): rdx, rsi
    cmpq %rsi, %rdx
    jle 2f
    xchgq %rdx, %rsi
2:
    
    # Compare-swap (4,5): rdi, r10
    cmpq %r10, %rdi
    jle 3f
    xchgq %rdi, %r10
3:
    
    # Compare-swap (6,7): r11, r12
    cmpq %r12, %r11
    jle 4f
    xchgq %r11, %r12
4:
    
    # Compare-swap (0,2): rax, rdx
    cmpq %rdx, %rax
    jle 5f
    xchgq %rax, %rdx
5:
    
    # Compare-swap (1,3): rcx, rsi
    cmpq %rsi, %rcx
    jle 6f
    xchgq %rcx, %rsi
6:
    
    # Compare-swap (4,6): rdi, r11
    cmpq %r11, %rdi
    jle 7f
    xchgq %rdi, %r11
7:
    
    # Compare-swap (5,7): r10, r12
    cmpq %r12, %r10
    jle 8f
    xchgq %r10, %r12
8:
    
    # Compare-swap (0,4): rax, rdi
    cmpq %rdi, %rax
    jle 9f
    xchgq %rax, %rdi
9:
    
    # Compare-swap (1,5): rcx, r10
    cmpq %r10, %rcx
    jle 10f
    xchgq %rcx, %r10
10:
    
    # Compare-swap (2,6): rdx, r11
    cmpq %r11, %rdx
    jle 11f
    xchgq %rdx, %r11
11:
    
    # Compare-swap (3,7): rsi, r12
    cmpq %r12, %rsi
    jle 12f
    xchgq %rsi, %r12
12:
    
    # Compare-swap (1,2): rcx, rdx
    cmpq %rdx, %rcx
    jle 13f
    xchgq %rcx, %rdx
13:
    
    # Compare-swap (3,4): rsi, rdi
    cmpq %rdi, %rsi
    jle 14f
    xchgq %rsi, %rdi
14:
    
    # Compare-swap (5,6): r10, r11
    cmpq %r11, %r10
    jle 15f
    xchgq %r10, %r11
15:
    
    # Compare-swap (0,1): rax, rcx
    cmpq %rcx, %rax
    jle 16f
    xchgq %rax, %rcx
16:
    
    # Compare-swap (2,3): rdx, rsi
    cmpq %rsi, %rdx
    jle 17f
    xchgq %rdx, %rsi
17:
    
    # Compare-swap (4,5): rdi, r10
    cmpq %r10, %rdi
    jle 18f
    xchgq %rdi, %r10
18:
    
    # Compare-swap (6,7): r11, r12
    cmpq %r12, %r11
    jle 19f
    xchgq %r11, %r12
19:
    
    # Store sorted values back to stack
    movq %rax, 0(%rsp)
    movq %rcx, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rsi, 24(%rsp)
    movq %rdi, 32(%rsp)
    movq %r10, 40(%rsp)
    movq %r11, 48(%rsp)
    movq %r12, 56(%rsp)
    
    # Store back to memory
    vmovdqu (%rsp), %ymm0
    vmovdqu %ymm0, (%rbx)
    
    addq $64, %rsp
    
    # Advance to next group
    addq $64, %rbx
    incq %r9
    cmpq %r8, %r9
    jl .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
