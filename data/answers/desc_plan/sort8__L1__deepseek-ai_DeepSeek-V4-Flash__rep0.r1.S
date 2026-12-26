    .text
    .globl sort8

# void sort8(long n, long *a)
# rdi = n (multiple of 8), rsi = a

sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # r12 = group_count = n / 8
    movq %rdi, %r12
    shrq $3, %r12
    
    # r13 = a (base pointer)
    movq %rsi, %r13
    
    # rbx = current group pointer
    movq %r13, %rbx
    
    xorl %ecx, %ecx    # group counter

.Lloop:
    cmpq %r12, %rcx
    jae .Ldone
    
    # Load 8 longs (64 bytes) into two ymm registers
    # ymm0 = elements 0..3 (bytes 0..31)
    # ymm1 = elements 4..7 (bytes 32..63)
    vmovdqu (%rbx), %ymm0
    vmovdqu 32(%rbx), %ymm1
    
    # Sorting network for 8 elements using compare-exchange operations.
    # We'll use the standard 8-element sorting network (19 comparators).
    # Strategy: use shuffles to bring compared elements into the same 128-bit lane,
    # compare within lanes, then blend to select min/max.
    
    # ---------- Approach: Sort using SSE-like operations on 64-bit elements ----------
    # Extract the 8 individual elements into regular registers, sort with scalar
    # compare-exchange, then repack. This is simplest and definitely correct.
    
    # Store initial values to stack for scalar sorting
    subq $64, %rsp
    vmovdqu %ymm0, (%rsp)
    vmovdqu %ymm1, 32(%rsp)
    
    # Load all 8 values into registers
    movq (%rsp), %rax
    movq 8(%rsp), %rdx
    movq 16(%rsp), %rsi
    movq 24(%rsp), %rdi
    movq 32(%rsp), %r8
    movq 40(%rsp), %r9
    movq 48(%rsp), %r10
    movq 56(%rsp), %r11
    
    # Sorting network using scalar compare-exchange
    # This implements the optimal 19-comparator network for 8 elements
    
    # Comparator (0,1)
    cmpq %rdx, %rax
    jle 1f
    xchgq %rax, %rdx
1:
    # Comparator (2,3)
    cmpq %rdi, %rsi
    jle 2f
    xchgq %rsi, %rdi
2:
    # Comparator (4,5)
    cmpq %r9, %r8
    jle 3f
    xchgq %r8, %r9
3:
    # Comparator (6,7)
    cmpq %r11, %r10
    jle 4f
    xchgq %r10, %r11
4:
    # Comparator (0,2)
    cmpq %rsi, %rax
    jle 5f
    xchgq %rax, %rsi
5:
    # Comparator (1,3)
    cmpq %rdi, %rdx
    jle 6f
    xchgq %rdx, %rdi
6:
    # Comparator (4,6)
    cmpq %r10, %r8
    jle 7f
    xchgq %r8, %r10
7:
    # Comparator (5,7)
    cmpq %r11, %r9
    jle 8f
    xchgq %r9, %r11
8:
    # Comparator (1,2)
    cmpq %rsi, %rdx
    jle 9f
    xchgq %rdx, %rsi
9:
    # Comparator (5,6)
    cmpq %r10, %r9
    jle 10f
    xchgq %r9, %r10
10:
    # Comparator (0,4)
    cmpq %r8, %rax
    jle 11f
    xchgq %rax, %r8
11:
    # Comparator (1,5)
    cmpq %r9, %rdx
    jle 12f
    xchgq %rdx, %r9
12:
    # Comparator (2,6)
    cmpq %r10, %rsi
    jle 13f
    xchgq %rsi, %r10
13:
    # Comparator (3,7)
    cmpq %r11, %rdi
    jle 14f
    xchgq %rdi, %r11
14:
    # Comparator (2,4)
    cmpq %r8, %rsi
    jle 15f
    xchgq %rsi, %r8
15:
    # Comparator (3,5)
    cmpq %r9, %rdi
    jle 16f
    xchgq %rdi, %r9
16:
    # Comparator (1,2)
    cmpq %rsi, %rdx
    jle 17f
    xchgq %rdx, %rsi
17:
    # Comparator (3,4)
    cmpq %r8, %rdi
    jle 18f
    xchgq %rdi, %r8
18:
    # Comparator (5,6)
    cmpq %r10, %r9
    jle 19f
    xchgq %r9, %r10
19:
    
    # Store sorted values back
    movq %rax, (%rsp)
    movq %rdx, 8(%rsp)
    movq %rsi, 16(%rsp)
    movq %rdi, 24(%rsp)
    movq %r8, 32(%rsp)
    movq %r9, 40(%rsp)
    movq %r10, 48(%rsp)
    movq %r11, 56(%rsp)
    
    # Copy back to original group
    vmovdqu (%rsp), %ymm0
    vmovdqu 32(%rsp), %ymm1
    addq $64, %rsp
    
    vmovdqu %ymm0, (%rbx)
    vmovdqu %ymm1, 32(%rbx)
    
    # Advance to next group
    addq $64, %rbx
    incq %rcx
    jmp .Lloop

.Ldone:
    popq %r13
    popq %r12
    popq %rbx
    ret
