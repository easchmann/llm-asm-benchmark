    .text
    .globl sort8
    .type sort8, @function

sort8:
    # System V: rdi = n, rsi = a
    pushq %rbp
    movq %rsp, %rbp
    
    # Check if n is 0 (shouldn't happen per spec, but safe)
    testq %rdi, %rdi
    jz .Ldone
    
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # rdi = n (number of elements)
    # rsi = a (base pointer)
    # We'll process 8 elements at a time
    movq %rdi, %r8      # r8 = n
    shrq $3, %r8        # r8 = number of 8-element groups
    
    # Use xmm registers for comparisons
    xorl %r9d, %r9d     # group index = 0
    
.Lgroup_loop:
    # Load current group of 8 elements into ymm registers
    leaq (%rsi, %r9, 8), %r10    # r10 = a + 8*g (in bytes)
    vmovdqu (%r10), %ymm0        # ymm0 = elements 0..7
    
    # We'll implement the sorting network for 8 elements
    # using registers for the 8 values
    vextracti128 $1, %ymm0, %xmm1   # xmm1 = elements 4..7
    vmovdqu %xmm0, %xmm2            # xmm2 = elements 0..3
    
    # Extract all 8 elements into xmm registers
    vpextrq $0, %xmm2, %rax         # a[0]
    vpextrq $1, %xmm2, %rbx         # a[1]
    vpextrq $2, %xmm2, %rcx         # a[2]
    vpextrq $3, %xmm2, %rdx         # a[3]
    vpextrq $0, %xmm1, %r8          # a[4]
    vpextrq $1, %xmm1, %r11         # a[5]
    vpextrq $2, %xmm1, %r12         # a[6]
    vpextrq $3, %xmm1, %r13         # a[7]
    
    # Now implement the 19 compare-exchange operations
    # NET[0] = {0,1}
    cmpq %rbx, %rax
    jle 1f
    xchgq %rbx, %rax
1:
    # NET[1] = {2,3}
    cmpq %rdx, %rcx
    jle 2f
    xchgq %rdx, %rcx
2:
    # NET[2] = {4,5}
    cmpq %r11, %r8
    jle 3f
    xchgq %r11, %r8
3:
    # NET[3] = {6,7}
    cmpq %r13, %r12
    jle 4f
    xchgq %r13, %r12
4:
    # NET[4] = {0,2}
    cmpq %rcx, %rax
    jle 5f
    xchgq %rcx, %rax
5:
    # NET[5] = {1,3}
    cmpq %rdx, %rbx
    jle 6f
    xchgq %rdx, %rbx
6:
    # NET[6] = {4,6}
    cmpq %r12, %r8
    jle 7f
    xchgq %r12, %r8
7:
    # NET[7] = {5,7}
    cmpq %r13, %r11
    jle 8f
    xchgq %r13, %r11
8:
    # NET[8] = {1,2}
    cmpq %rcx, %rbx
    jle 9f
    xchgq %rcx, %rbx
9:
    # NET[9] = {5,6}
    cmpq %r12, %r11
    jle 10f
    xchgq %r12, %r11
10:
    # NET[10] = {0,4}
    cmpq %r8, %rax
    jle 11f
    xchgq %r8, %rax
11:
    # NET[11] = {3,7}
    cmpq %r13, %rdx
    jle 12f
    xchgq %r13, %rdx
12:
    # NET[12] = {1,5}
    cmpq %r11, %rbx
    jle 13f
    xchgq %r11, %rbx
13:
    # NET[13] = {2,6}
    cmpq %r12, %rcx
    jle 14f
    xchgq %r12, %rcx
14:
    # NET[14] = {1,4}
    cmpq %r8, %rbx
    jle 15f
    xchgq %r8, %rbx
15:
    # NET[15] = {3,6}
    cmpq %r12, %rdx
    jle 16f
    xchgq %r12, %rdx
16:
    # NET[16] = {2,4}
    cmpq %r8, %rcx
    jle 17f
    xchgq %r8, %rcx
17:
    # NET[17] = {3,5}
    cmpq %r11, %rdx
    jle 18f
    xchgq %r11, %rdx
18:
    # NET[18] = {3,4}
    cmpq %r8, %rdx
    jle 19f
    xchgq %r8, %rdx
19:
    
    # Store results back
    vmovq %rax, %xmm0
    vpinsrq $1, %rbx, %xmm0, %xmm0
    vpinsrq $2, %rcx, %xmm0, %xmm0
    vpinsrq $3, %rdx, %xmm0, %xmm0
    vmovq %r8, %xmm1
    vpinsrq $1, %r11, %xmm1, %xmm1
    vpinsrq $2, %r12, %xmm1, %xmm1
    vpinsrq $3, %r13, %xmm1, %xmm1
    vinserti128 $1, %xmm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%r10)
    
    # Next group
    incq %r9
    cmpq %r8, %r9
    jl .Lgroup_loop
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

.Ldone:
    popq %rbp
    ret
    .size sort8, .-sort8
