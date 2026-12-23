    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each group of 8 elements in a

sort8:
    // rdi = n (multiple of 8)
    // rsi = a (pointer to array)
    
    // Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    // rbx = pointer to current group
    mov %rsi, %rbx
    // rcx = number of groups
    mov %rdi, %rcx
    shr $3, %rcx
    
    // Load constants for min/max operations
    vmovdqa .Lsort_constants(%rip), %ymm15
    
.Lgroup_loop:
    // Load 8 longs from current group
    vmovdqu (%rbx), %ymm0
    
    // Sorting network for 8 elements using compare-exchange
    // Stage 1: compare-exchange (0,7), (1,6), (2,5), (3,4)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4e, %ymm1, %ymm1   // reverse order
    vpminq %ymm1, %ymm0, %ymm2
    vpmaxq %ymm1, %ymm0, %ymm3
    vpermq $0x4e, %ymm3, %ymm3   // put back in place
    vpblendd $0xcc, %ymm2, %ymm3, %ymm0  // combine: lower half min, upper half max
    
    // Stage 2: compare-exchange (0,3), (1,2), (4,7), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0xb1, %ymm1, %ymm1   // swap pairs
    vpminq %ymm1, %ymm0, %ymm2
    vpmaxq %ymm1, %ymm0, %ymm3
    vpblendd $0xaa, %ymm2, %ymm3, %ymm0
    
    // Stage 3: compare-exchange (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpshufd $0x4e, %ymm1, %ymm1  // shuffle
    vpminq %ymm1, %ymm0, %ymm2
    vpmaxq %ymm1, %ymm0, %ymm3
    vpblendd $0x55, %ymm2, %ymm3, %ymm0
    
    // Stage 4: compare-exchange (1,2), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x39, %ymm1, %ymm1   // rotate
    vpminq %ymm1, %ymm0, %ymm2
    vpmaxq %ymm1, %ymm0, %ymm3
    vpblendd $0x66, %ymm2, %ymm3, %ymm0
    
    // Stage 5: compare-exchange (0,3), (4,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4e, %ymm1, %ymm1
    vpminq %ymm1, %ymm0, %ymm2
    vpmaxq %ymm1, %ymm0, %ymm3
    vpblendd $0xcc, %ymm2, %ymm3, %ymm0
    
    // Stage 6: compare-exchange (1,2), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x39, %ymm1, %ymm1
    vpminq %ymm1, %ymm0, %ymm2
    vpmaxq %ymm1, %ymm0, %ymm3
    vpblendd $0x66, %ymm2, %ymm3, %ymm0
    
    // Stage 7: compare-exchange (2,3), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0x1b, %ymm1, %ymm1
    vpminq %ymm1, %ymm0, %ymm2
    vpmaxq %ymm1, %ymm0, %ymm3
    vpblendd $0x0c, %ymm2, %ymm3, %ymm0
    
    // Store sorted group
    vmovdqu %ymm0, (%rbx)
    
    // Next group
    add $64, %rbx
    dec %rcx
    jnz .Lgroup_loop
    
    // Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    
    .section .rodata
.align 32
.Lsort_constants:
    .long 0,0,0,0,0,0,0,0   // placeholder (not used in this implementation)
    
    .size sort8, .-sort8
