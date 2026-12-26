    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each group of 8 elements in a

sort8:
    // rdi = n (multiple of 8)
    // rsi = a (pointer to array)
    
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %rbx          // rbx = current group pointer
    mov %rdi, %rcx
    shr $3, %rcx            // rcx = number of groups

.Lgroup_loop:
    // Load 8 longs (64-bit) from current group
    vmovdqu (%rbx), %ymm0

    // -------------------------------------------------------------
    // Bitonic sorting network for 8 elements (each at a time)
    // Uses compare-exchange implemented with vpcmpgtq + vpblendvb
    // -------------------------------------------------------------

    // Stage 1: compare-exchange (0,7), (1,6), (2,5), (3,4)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4e, %ymm1, %ymm1          // reverse all 4 qwords
    vpcmpgtq %ymm0, %ymm1, %ymm4        // mask = (y1 > y0) ? -1 : 0
    vpblendvb %ymm4, %ymm1, %ymm0, %ymm2 // min = blend
    vpblendvb %ymm4, %ymm0, %ymm1, %ymm3 // max = opposite blend
    vpermq $0x4e, %ymm3, %ymm3
    vpblendd $0xcc, %ymm2, %ymm3, %ymm0 // combine halves: low = smaller, high = larger

    // Stage 2: compare-exchange (0,3), (1,2), (4,7), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0xb1, %ymm1, %ymm1          // swap within pairs (0<->2, 1<->3)
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vpblendvb %ymm4, %ymm1, %ymm0, %ymm2
    vpblendvb %ymm4, %ymm0, %ymm1, %ymm3
    vpblendd $0xaa, %ymm2, %ymm3, %ymm0

    // Stage 3: compare-exchange (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpshufd $0x4e, %ymm1, %ymm1         // shuffle dwords to swap within qwords
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vpblendvb %ymm4, %ymm1, %ymm0, %ymm2
    vpblendvb %ymm4, %ymm0, %ymm1, %ymm3
    vpblendd $0x55, %ymm2, %ymm3, %ymm0

    // Stage 4: compare-exchange (1,2), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x39, %ymm1, %ymm1          // rotate qwords left by one
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vpblendvb %ymm4, %ymm1, %ymm0, %ymm2
    vpblendvb %ymm4, %ymm0, %ymm1, %ymm3
    vpblendd $0x66, %ymm2, %ymm3, %ymm0

    // Stage 5: compare-exchange (0,3), (4,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4e, %ymm1, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vpblendvb %ymm4, %ymm1, %ymm0, %ymm2
    vpblendvb %ymm4, %ymm0, %ymm1, %ymm3
    vpblendd $0xcc, %ymm2, %ymm3, %ymm0

    // Stage 6: compare-exchange (1,2), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x39, %ymm1, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vpblendvb %ymm4, %ymm1, %ymm0, %ymm2
    vpblendvb %ymm4, %ymm0, %ymm1, %ymm3
    vpblendd $0x66, %ymm2, %ymm3, %ymm0

    // Stage 7: compare-exchange (2,3), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0x1b, %ymm1, %ymm1          // swap position 2↔3, 6↔7
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vpblendvb %ymm4, %ymm1, %ymm0, %ymm2
    vpblendvb %ymm4, %ymm0, %ymm1, %ymm3
    vpblendd $0x0c, %ymm2, %ymm3, %ymm0

    // Store sorted result
    vmovdqu %ymm0, (%rbx)

    add $64, %rbx
    dec %rcx
    jnz .Lgroup_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size sort8, .-sort8
